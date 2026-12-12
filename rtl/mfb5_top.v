// MFB-5 板级顶层。左右两路使用相同复位、时钟和开始脉冲，LFSR 同步运行。
module mfb5_top #(parameter integer CLK_FREQ = 50_000_000)(
    input wire clk, sw_reset, sw_dual,
    input wire key_start, key_clear, key_mode, key_left, key_right,
    output wire [6:0] segments,
    output wire [7:0] digits,
    output wire led_left, led_right, stimulus, speaker
);
    localparam IDLE=0, WAITING=1, TIMING=2, RESULT=3, FOUL=4, TIMEOUT=5;
    reg [2:0] reset_sync = 0;
    reg [1:0] dual_sync = 0;
    always @(posedge clk) begin
        reset_sync <= {reset_sync[1:0],!sw_reset};
        dual_sync <= {dual_sync[0],sw_dual};
    end
    wire rst_n = reset_sync[2];
    wire clear, start_l, start_r, stop_l, stop_r;
    reg dual;
    // Clear 时采样玩法，防止拨动开关改变进行中的比赛。
    always @(posedge clk) begin
        if (!rst_n || clear) dual <= dual_sync[1];
    end

    wire [2:0] state_l, state_r;
    wire [9:0] time_l, time_r, avg;
    wire [20:0] display_l, display_r;
    wire light_l, light_r, save_r, avg_valid;
    wire start = start_r && (!dual || start_l);
    wire foul_l = state_l == FOUL;
    wire foul_r = state_r == FOUL;
    wire foul = foul_r || (dual && foul_l);
    wire done = foul || (state_r >= RESULT && (!dual || state_l >= RESULT));
    wire single_save = save_r && !dual;
    // 一方抢跑后立即中止另一方，禁止第二次起跑直至 Clear。
    reaction_core #(.CLK_FREQ(CLK_FREQ)) left_core (
        .clk(clk), .rst_n(rst_n), .start_pulse(start && dual),
        .stop_pulse(stop_l), .clear_pulse(clear || (dual && foul_r && !foul_l)),
        .test_state(state_l), .reaction_time(time_l), .stimulus_led(light_l), .save_pulse()
    );
    reaction_core #(.CLK_FREQ(CLK_FREQ)) right_core (
        .clk(clk), .rst_n(rst_n), .start_pulse(start),
        .stop_pulse(stop_r), .clear_pulse(clear || (dual && foul_l && !foul_r)),
        .test_state(state_r), .reaction_time(time_r), .stimulus_led(light_r), .save_pulse(save_r)
    );
    recent_average stats(clk, rst_n, single_save, time_r, avg, avg_valid);

    // 单人时左侧复用原译码器显示平均值，右侧保留原查询流程。
    reaction_peripheral #(.CLK_FREQ(CLK_FREQ)) left_ui (
        .clk(clk), .rst_n(rst_n), .key_start(key_start), .key_stop(key_left),
        .key_clear(key_clear), .key_mode(1'b0), .start_pulse(start_l),
        .stop_pulse(stop_l), .clear_pulse(), .test_state(state_l),
        .reaction_time(dual ? time_l : avg), .save_pulse(1'b0), .display_segments(display_l)
    );
    reaction_peripheral #(.CLK_FREQ(CLK_FREQ)) right_ui (
        .clk(clk), .rst_n(rst_n), .key_start(key_start), .key_stop(key_right),
        .key_clear(key_clear), .key_mode(key_mode && !dual), .start_pulse(start_r),
        .stop_pulse(stop_r), .clear_pulse(clear), .test_state(state_r),
        .reaction_time(time_r), .save_pulse(single_save), .display_segments(display_r)
    );

    function [6:0] grade;
        input [9:0] score;
        begin
            if (score < 150) grade = 7'b1011011;      // S
            else if (score < 200) grade = 7'b1110111; // A
            else if (score < 250) grade = 7'b0011111; // b
            else if (score < 300) grade = 7'b1001110; // C
            else grade = 7'b0111101;                  // d
        end
    endfunction
    localparam [20:0] DASH = {3{7'b0000001}};
    wire [27:0] left_frame = dual ?
        {state_l == RESULT ? grade(time_l) : 7'd0, foul_r && !foul_l ? DASH : display_l} :
        (state_r == WAITING || state_r == TIMING ? 28'd0 :
         {7'b1110111, avg_valid ? display_l : DASH});
    // 查询后右侧数字可能属于另一轮，收起本轮评级，避免误读。
    reg [1:0] mode_sync;
    reg hide_grade;
    always @(posedge clk) begin
        mode_sync <= {mode_sync[0],key_mode};
        if (!rst_n || clear || start) hide_grade <= 0;
        else if (!dual && mode_sync[1] && state_r == RESULT) hide_grade <= 1;
    end
    wire [27:0] right_frame = {state_r == RESULT && !hide_grade ? grade(time_r) : 7'd0,
                               dual && foul_l && !foul_r ? DASH : display_r};
    mfb5_scan #(.CLK_FREQ(CLK_FREQ)) scan(clk, rst_n, {left_frame,right_frame}, segments, digits);

    // 三态灯：高红、低绿、高阻灭。平局双绿，双方无效双红。
    wire left_wins = foul_r ? !foul_l : (!foul_l && time_l < time_r);
    wire right_wins = foul_l ? !foul_r : (!foul_r && time_r < time_l);
    wire invalid = (foul_l && foul_r) || (state_l == TIMEOUT && state_r == TIMEOUT);
    assign led_left = dual && done ? (invalid || right_wins) : 1'bz;
    assign led_right = dual && done ? (invalid || left_wins) : 1'bz;
    assign stimulus = !foul && (light_r || (dual && light_l)) ? 1'b1 : 1'bz;

    wire timeout = state_r == TIMEOUT || (dual && state_l == TIMEOUT);
    mfb5_audio #(.CLK_FREQ(CLK_FREQ)) audio(
        .clk(clk), .rst_n(rst_n), .clear(clear), .start(start), .done(done),
        .foul(foul), .timeout(timeout), .win(dual && (left_wins || right_wins)),
        .speaker(speaker)
    );
endmodule
