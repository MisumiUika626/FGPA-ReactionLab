// 双路计时与按键处理，共用开始事件，单人模式独占成绩存储。
module reaction_game #(parameter integer CLK_FREQ = 50_000_000)(
    input wire clk, rst_n, dual,
    input wire key_start, key_clear, key_mode, key_left, key_right,
    output wire clear, start, light_l, light_r, avg_valid,
    output wire foul_l, foul_r,
    output wire [2:0] state_l, state_r,
    output wire [9:0] time_l, time_r,
    output wire [20:0] display_l, display_r
);
    localparam FOUL = 3'd4;
    wire start_l, start_r, stop_l, stop_r, save_r;
    wire [9:0] avg;
    assign start = start_r && (!dual || start_l);
    assign foul_l = state_l == FOUL;
    assign foul_r = state_r == FOUL;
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
endmodule
