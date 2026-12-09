`timescale 1ns/1ps
module tb_reaction_top;
    localparam [20:0] ZERO = 21'b1111110_1111110_1111110;
    localparam [20:0] BLANK = 21'd0;
    localparam [20:0] ONE = 21'b1111110_1111110_0110000;

    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0, key_start = 0, key_stop = 0, key_clear = 0, key_mode = 0;
    wire stimulus_led;
    wire [20:0] display_segments;

    top #(.CLK_FREQ(10_000)) dut (
        .clk(clk), .rst_n(rst_n), .key_start(key_start), .key_stop(key_stop),
        .key_clear(key_clear), .key_mode(key_mode), .stimulus_led(stimulus_led),
        .display_segments(display_segments)
    );

    task check;
        input condition;
        input [255:0] label;
        begin
            if (condition !== 1'b1) begin
                $display("FAIL %0s", label);
                $stop;
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        check(display_segments == ZERO, "reset display");
        {key_start, key_stop} = 2'b11;
        repeat (250) @(negedge clk);
        check(dut.test_state == 0, "held Stop blocks Start");
        {key_start, key_stop} = 2'b00;
        repeat (30) @(negedge clk);

        key_start = 1;
        repeat (250) @(negedge clk);
        key_start = 0;
        check(dut.test_state == 1 && display_segments == BLANK, "Start enters blank WAIT");
        key_mode = 1;
        repeat (250) @(negedge clk);
        key_mode = 0;
        check(dut.test_state == 1 && display_segments == BLANK, "Mode ignored in WAIT");
        @(posedge stimulus_led);
        repeat (12) @(negedge clk);
        key_stop = 1;
        @(negedge clk);
        key_stop = 0;
        repeat (30) @(negedge clk);
        check(dut.test_state == 3 && !stimulus_led, "one-clock Stop captured");
        check(display_segments == ONE, "1 ms result displayed");
        check(dut.peripheral.count == 1, "exactly one score saved");

        key_clear = 1;
        repeat (250) @(negedge clk);
        key_clear = 0;
        check(dut.test_state == 0 && display_segments == ZERO, "Clear resets current test");
        key_mode = 1;
        repeat (250) @(negedge clk);
        key_mode = 0;
        check(display_segments == ONE && dut.peripheral.count == 1, "History retains score");
        $display("PASS tb_reaction_top");
        $finish;
    end

    initial begin
        #700000;
        $display("FAIL integration watchdog");
        $stop;
    end
endmodule
