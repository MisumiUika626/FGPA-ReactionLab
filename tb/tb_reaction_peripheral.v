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

    reg  [2:0]  test_state    = 3'b000;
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

    // ------------------- 按键动作 -------------------
    task press_start; begin key_start = 1'b1; #30000; key_start = 1'b0; #20000; end endtask
    task press_stop;  begin key_stop  = 1'b1; #30000; key_stop  = 1'b0; #20000; end endtask
    task press_clear; begin key_clear = 1'b1; #30000; key_clear = 1'b0; #20000; end endtask
    task press_mode;  begin key_mode  = 1'b1; #30000; key_mode  = 1'b0; #20000; end endtask

    task check(input integer got, input integer expect, input [255:0] name);
        begin
            if (got === expect)
                $display("  PASS  %0s (act=%0d)", name, got);
            else
                $display("  FAIL  %0s (expect=%0d act=%0d)", name, expect, got);
        end
    endtask

    task show_mode(input [255:0] tag);
        begin
            $display("  [mode] after %0s -> %0d (0=TEST 1=HISTORY 2=MIN 3=MAX)", tag, dut.mode);
        end
    endtask

    initial begin
        $display("========== peripheral test start ==========");
        rst_n = 1'b0;
        #200;
        rst_n = 1'b1;
        #20;

        // ---------- 第一部分：TEST 模式下的按键 ----------
        press_start;  check(n_start, 1, "tap Start");
        press_start;  check(n_start, 2, "tap Start again");

        key_start = 1'b1; #200000; key_start = 1'b0; #20000;
        check(n_start, 3, "long press Start no repeat");

        key_stop = 1'b1; #4000; key_stop = 1'b0; #20000;
        check(n_stop, 1, "tap Stop");

        key_stop = 1'b1; #200000; key_stop = 1'b0; #20000;
        check(n_stop, 2, "long press Stop no repeat");

        press_clear; check(n_clear, 1, "Clear");

        // ---------- 第二部分：模式切换 ----------
        press_mode;  show_mode("Mode x1");
        press_start; check(n_start, 3, "Start in HISTORY sends nothing");

        press_mode; press_mode; press_mode;
        show_mode("Mode x4 total");
        press_start; check(n_start, 4, "Start back in TEST works");

        // ---------- 第三部分：Clear 优先于 Mode ----------
        press_mode;  show_mode("Mode x1 (HISTORY)");
        press_clear; check(n_clear, 2, "Clear in HISTORY");
        show_mode("after Clear");
        press_start; check(n_start, 5, "Start after Clear works");

        // ---------- 第四部分：测试进行中不许切模式 ----------
        test_state = 3'b001;
        #1000;
        press_mode;
        show_mode("Mode during WAIT (should stay 0)");
        test_state = 3'b000;
        #1000;
        press_start; check(n_start, 6, "Start after WAIT ends");

        if (!err_width) $display("  PASS  all pulses are 1 clock wide");
        else            $display("  FAIL  some pulse wider than 1 clock");

        $display("========== peripheral test end ==========");
        #2000;
        $finish;
    end

endmodule
