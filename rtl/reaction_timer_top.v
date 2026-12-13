// MFB-5 板级顶层。左右两路使用相同复位、时钟和开始脉冲，LFSR 同步运行。
module reaction_timer_top #(parameter integer CLK_FREQ = 50_000_000)(
    input wire clk, sw_reset, sw_dual,
    input wire key_start, key_clear, key_mode, key_left, key_right,
    output wire [6:0] segments,
    output wire [7:0] digits,
    output wire led_left, led_right, stimulus, speaker
);
    wire rst_n, dual, clear, start, light_l, light_r, avg_valid;
    wire foul_l, foul_r, done, foul, timeout, win;
    wire [2:0] state_l, state_r;
    wire [9:0] time_l, time_r;
    wire [20:0] display_l, display_r;
    wire [27:0] left_frame, right_frame;

    reaction_mode mode_ctrl (
        .clk(clk), .sw_reset(sw_reset), .sw_dual(sw_dual),
        .clear(clear), .rst_n(rst_n), .dual(dual)
    );

    reaction_game #(.CLK_FREQ(CLK_FREQ)) game (
        .clk(clk), .rst_n(rst_n), .dual(dual),
        .key_start(key_start), .key_clear(key_clear), .key_mode(key_mode),
        .key_left(key_left), .key_right(key_right),
        .clear(clear), .start(start), .light_l(light_l), .light_r(light_r),
        .avg_valid(avg_valid), .foul_l(foul_l), .foul_r(foul_r),
        .state_l(state_l), .state_r(state_r), .time_l(time_l), .time_r(time_r),
        .display_l(display_l), .display_r(display_r)
    );

    reaction_judge judge (
        .dual(dual), .foul_l(foul_l), .foul_r(foul_r), .light_l(light_l), .light_r(light_r),
        .state_l(state_l), .state_r(state_r), .time_l(time_l), .time_r(time_r),
        .done(done), .foul(foul), .timeout(timeout), .win(win),
        .led_left(led_left), .led_right(led_right), .stimulus(stimulus)
    );

    reaction_display display_ctrl (
        .clk(clk), .rst_n(rst_n), .dual(dual), .clear(clear), .start(start),
        .key_mode(key_mode), .foul_l(foul_l), .foul_r(foul_r), .avg_valid(avg_valid),
        .state_l(state_l), .state_r(state_r), .time_l(time_l), .time_r(time_r),
        .display_l(display_l), .display_r(display_r),
        .left_frame(left_frame), .right_frame(right_frame)
    );

    mfb5_scan #(.CLK_FREQ(CLK_FREQ)) scan(clk, rst_n, {left_frame,right_frame}, segments, digits);

    mfb5_audio #(.CLK_FREQ(CLK_FREQ)) audio(
        .clk(clk), .rst_n(rst_n), .clear(clear), .start(start), .done(done),
        .foul(foul), .timeout(timeout), .win(win),
        .speaker(speaker)
    );
endmodule
