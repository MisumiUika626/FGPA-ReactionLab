`timescale 1ns/1ps

module tb_reaction_peripheral;

    // 时间压缩 1000 倍：CLK_FREQ 用 50_000，使 1 个 tick = 1 us（时间比值与真实一致）
    localparam integer TB_CLK_FREQ = 50_000;

    reg         clk = 1'b0;
    reg         rst_n = 1'b0;
    reg         key_start = 1'b0;
    reg         key_stop  = 1'b0;
    reg         key_clear = 1'b0;
    reg         key_mode  = 1'b0;

    wire        start_pulse, stop_pulse, clear_pulse;
    wire [20:0] display_segments;

    reg  [2:0]  test_state    = 3'b000;   // 本阶段先手动置常量，后面接 core 再改
    reg  [9:0]  reaction_time = 10'd0;
    reg         save_pulse    = 1'b0;

    always #10 clk = ~clk;                // 20 ns 周期

    reaction_peripheral #(.CLK_FREQ(TB_CLK_FREQ)) dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .key_start  (key_start),
        .key_stop   (key_stop),
        .key_clear  (key_clear),
        .key_mode   (key_mode),
        .start_pulse(start_pulse),
        .stop_pulse (stop_pulse),
        .clear_pulse(clear_pulse),
        .test_state (test_state),
        .reaction_time(reaction_time),
        .save_pulse (save_pulse),
        .display_segments(display_segments)
    );

    // ------------------- 自动统计与检查 -------------------
    integer n_start = 0, n_stop = 0, n_clear = 0;
    reg     pre_start = 1'b0, pre_stop = 1'b0, pre_clear = 1'b0;
    reg     err_width = 1'b0;

    always @(posedge clk) begin
        if (start_pulse && pre_start) err_width = 1'b1;
        if (stop_pulse  && pre_stop ) err_width = 1'b1;
        if (clear_pulse && pre_clear) err_width = 1'b1;
        pre_start = start_pulse;
        pre_stop  = stop_pulse;
        pre_clear = clear_pulse;
        if (start_pulse) n_start = n_start + 1;
        if (stop_pulse ) n_stop  = n_stop  + 1;
        if (clear_pulse) n_clear = n_clear + 1;
    end

    task check(input integer got, input integer expect, input [255:0] name);
        begin
            if (got == expect)
                $display("  PASS  %0s : 脉冲 %0d 次", name, got);
            else
                $display("  FAIL  %0s : 期望 %0d 次，实际 %0d 次", name, expect, got);
        end
    endtask

    initial begin
        $display("========== 按键模块测试开始 ==========");
        rst_n = 1'b0;
        #200;
        rst_n = 1'b1;
        #20;

        // 用例 1：短按 Start 30 us
        key_start = 1'b1; #30000; key_start = 1'b0; #20000;
        check(n_start, 1, "短按 Start");

        // 用例 2：松开再按一次
        key_start = 1'b1; #30000; key_start = 1'b0; #20000;
        check(n_start, 2, "释放后再按 Start");

        // 用例 3：长按 Start 200 us，不能重复触发
        key_start = 1'b1; #200000; key_start = 1'b0; #20000;
        check(n_start, 3, "长按 Start 不重复");

        // 用例 4：轻点 Stop 4 us，应当立刻出脉冲
        key_stop = 1'b1; #4000; key_stop = 1'b0; #20000;
        check(n_stop, 1, "轻点 Stop");

        // 用例 5：长按 Stop，不能重复触发
        key_stop = 1'b1; #200000; key_stop = 1'b0; #20000;
        check(n_stop, 2, "长按 Stop 不重复");

        // 用例 6：Clear
        key_clear = 1'b1; #30000; key_clear = 1'b0; #20000;
        check(n_clear, 1, "Clear");

        if (!err_width) $display("  PASS  所有脉冲均为单个时钟周期宽");
        else            $display("  FAIL  存在超过一个时钟周期的脉冲");

        $display("========== 测试结束 ==========");
        #2000;
        $finish;
    end

endmodule
