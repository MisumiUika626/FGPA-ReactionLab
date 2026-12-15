`timescale 1ns/1ps

module tb_reaction_peripheral;

    // 时间压缩 1000 倍：CLK_FREQ 用 50_000，使 1 个 tick = 1 us（比例与真实一致）
    localparam integer TB_CLK_FREQ = 50_000;

    // 期望的段码
    localparam [20:0] SEG_000  = 21'b1111110_1111110_1111110;
    localparam [20:0] SEG_001  = 21'b1111110_1111110_0110000;
    localparam [20:0] SEG_010  = 21'b1111110_0110000_1111110;
    localparam [20:0] SEG_100  = 21'b0110000_1111110_1111110;
    localparam [20:0] SEG_180  = 21'b0110000_1111111_1111110;
    localparam [20:0] SEG_250  = 21'b1101101_1011011_1111110;
    localparam [20:0] SEG_999  = 21'b1111011_1111011_1111011;
    localparam [20:0] SEG_DASH = 21'b0000001_0000001_0000001;
    localparam [20:0] SEG_ERR  = 21'b1001111_0000101_0000101;
    localparam [20:0] SEG_OFF  = 21'b0000000_0000000_0000000;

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

    always #10 clk = ~clk;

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

    // ------------------- 脉冲统计与宽度检查 -------------------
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

    // ------------------- 动作 -------------------
    task press_start; begin key_start = 1'b1; #30000; key_start = 1'b0; #20000; end endtask
    task press_stop;  begin key_stop  = 1'b1; #30000; key_stop  = 1'b0; #20000; end endtask
    task press_clear; begin key_clear = 1'b1; #30000; key_clear = 1'b0; #20000; end endtask
    task press_mode;  begin key_mode  = 1'b1; #30000; key_mode  = 1'b0; #20000; end endtask

    // 模拟 core 发一个保存脉冲（严格一个时钟周期）
    task save_val(input [9:0] v);
        begin
            @(negedge clk); reaction_time = v; save_pulse = 1'b1;
            @(negedge clk);                    save_pulse = 1'b0;
            @(negedge clk);
        end
    endtask

    // ------------------- 检查 -------------------
    task check(input integer got, input integer expect, input [255:0] name);
        begin
            if (got === expect) $display("  PASS  %0s (act=%0d)", name, got);
            else begin
                $display("  FAIL  %0s (expect=%0d act=%0d)", name, expect, got);
                $fatal(1, "Check failed!");
            end
        end
    endtask

   task check_seg(input [20:0] got, input [20:0] expect, input [255:0] name);
    begin
        if (got === expect)
            $display(" PASS %0s", name);
        else begin
            $display(" FAIL %0s", name);
            $fatal(1, "Segment check failed!");
        end
    end
endtask

    integer k;

    initial begin
        $display("========== peripheral test start ==========");
        rst_n = 1'b0;
        #200;
        rst_n = 1'b1;
        #200;

        // ============ 第一部分：按键 ============
        press_start;  check(n_start, 1, "tap Start");
        press_start;  check(n_start, 2, "tap Start again");
        key_start = 1'b1; #200000; key_start = 1'b0; #20000;
        check(n_start, 3, "long press Start no repeat");
        key_stop = 1'b1; #4000; key_stop = 1'b0; #20000;
        check(n_stop, 1, "tap Stop");
        key_stop = 1'b1; #200000; key_stop = 1'b0; #20000;
        check(n_stop, 2, "long press Stop no repeat");
        press_clear; check(n_clear, 1, "Clear");

        // ============ 第二部分：无记录时显示 --- ============
        press_mode;
        check_seg(display_segments, SEG_DASH, "empty HISTORY shows ---");
        press_mode; press_mode; press_mode;      // 回到 TEST

        // ============ 第三部分：保存三条成绩 ============
        save_val(10'd100);
        save_val(10'd250);
        save_val(10'd180);
        check(dut.count, 3, "count = 3");
        check(dut.vmin, 100, "vmin = 100");
        check(dut.vmax, 250, "vmax = 250");
        reaction_time = 10'd0; #200;              // 回到 IDLE 时测试值为 0
        check_seg(display_segments, SEG_000, "TEST idle shows 000");

        // ============ 第四部分：HISTORY 浏览 ============
        press_mode;                               // -> HISTORY
        check_seg(display_segments, SEG_180, "HISTORY newest = 180");
        press_stop;  check_seg(display_segments, SEG_250, "older -> 250");
        press_stop;  check_seg(display_segments, SEG_100, "older -> 100");
        press_stop;  check_seg(display_segments, SEG_100, "saturate at oldest");
        press_start; check_seg(display_segments, SEG_250, "newer -> 250");
        press_start; check_seg(display_segments, SEG_180, "back to newest 180");
        press_start; check_seg(display_segments, SEG_180, "saturate at newest");

        // ============ 第五部分：MIN / MAX ============
        press_mode;  check_seg(display_segments, SEG_100, "MIN shows 100");
        press_mode;  check_seg(display_segments, SEG_250, "MAX shows 250");
        press_mode;  check_seg(display_segments, SEG_000, "back to TEST");

        // ============ 第六部分：Clear 保留历史 ============
        press_clear;
        check(dut.count, 3, "Clear keeps history");
        check_seg(display_segments, SEG_000, "after Clear still TEST");

        // ============ 第七部分：写满 10 条并覆盖 ============
        for (k = 1; k <= 10; k = k + 1)
            save_val(k[9:0]);
        check(dut.count, 10, "count saturates at 10");
        check(dut.vmin, 1, "vmin becomes 1");
        check(dut.vmax, 250, "vmax stays 250");

        press_mode;                               // -> HISTORY
        check_seg(display_segments, SEG_010, "newest record = 10");
        for (k = 0; k < 9; k = k + 1)
            press_stop;
        check_seg(display_segments, SEG_001, "oldest record = 1 (overwritten)");
        press_stop;
        check_seg(display_segments, SEG_001, "saturate at oldest again");
        press_mode; press_mode; press_mode;       // 回到 TEST

        // ============ 第八部分：核态相关的显示 ============
        test_state = 3'b001; #200;
        check_seg(display_segments, SEG_OFF, "WAIT shows blank");
        test_state = 3'b100; #200;
        check_seg(display_segments, SEG_ERR, "FOUL shows Err");
        test_state = 3'b101; reaction_time = 10'd999; #200;
        check_seg(display_segments, SEG_999, "TIMEOUT shows 999");
        test_state = 3'b000; reaction_time = 10'd0; #200;
        check_seg(display_segments, SEG_000, "IDLE shows 000");

        if (!err_width) $display("  PASS  all pulses are 1 clock wide");
        else            $display("  FAIL  some pulse wider than 1 clock");

        $display("========== peripheral test end ==========");
        #2000;
        $finish;
    end

endmodule
