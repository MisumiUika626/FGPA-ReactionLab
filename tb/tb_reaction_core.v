`timescale 1ns/1ps
module tb_reaction_core;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0, start_pulse = 0, stop_pulse = 0, clear_pulse = 0;
    wire [2:0] test_state;
    wire [9:0] reaction_time;
    wire save_pulse, stimulus_led;

    reaction_core #(.CLK_FREQ(2000)) dut (
        .clk(clk), .rst_n(rst_n), .start_pulse(start_pulse),
        .stop_pulse(stop_pulse), .clear_pulse(clear_pulse),
        .test_state(test_state), .reaction_time(reaction_time),
        .save_pulse(save_pulse), .stimulus_led(stimulus_led)
    );

    task step;
        input start, stop, clear;
        begin
            @(negedge clk);
            {start_pulse, stop_pulse, clear_pulse} = {start, stop, clear};
            @(posedge clk);
            #1;
        end
    endtask

    task check;
        input [2:0] state;
        input [9:0] elapsed;
        input saved;
        begin
            if ({test_state, reaction_time, save_pulse, stimulus_led} !==
                {state, elapsed, saved, (state == 3'd2)}) begin
                $display("FAIL state=%d time=%d save=%b led=%b, expected state=%d time=%d save=%b",
                         test_state, reaction_time, save_pulse, stimulus_led, state, elapsed, saved);
                $stop;
            end
        end
    endtask

    task wait_for_led;
        input stop_on_last;
        integer cycles;
        integer wait_clocks;
        begin
            step(1, 0, 0);
            check(1, 0, 0);
            cycles = 0;
            wait_clocks = dut.wait_ms * 2;
            while (test_state == 3'd1 && cycles < 12001) begin
                cycles = cycles + 1;
                step(0, stop_on_last && cycles == wait_clocks, 0);
            end
            if (cycles < 2000 || cycles > 12000 || cycles % 2000 != 0 ||
                cycles != wait_clocks) begin
                $display("FAIL wait cycles=%d", cycles);
                $stop;
            end
            if (stop_on_last) check(4, 0, 0);
            else check(2, 0, 0);
        end
    endtask

    initial begin
        step(0, 0, 0);
        check(0, 0, 0);
        rst_n = 1;
        step(1, 1, 0);
        check(0, 0, 0);
        step(1, 0, 0);
        check(1, 0, 0);
        step(0, 1, 0);
        check(4, 0, 0);
        step(1, 1, 1);
        check(0, 0, 0);
        wait_for_led(1);
        step(0, 0, 1);
        wait_for_led(0);
        step(0, 1, 0);
        check(3, 0, 1);
        step(0, 1, 0);
        check(3, 0, 0);
        step(0, 0, 1);
        wait_for_led(0);
        step(0, 0, 0);
        check(2, 0, 0);
        step(0, 1, 0);
        check(3, 1, 1);
        step(0, 0, 1);
        wait_for_led(0);
        repeat (1997) step(0, 0, 0);
        check(2, 998, 0);
        step(0, 1, 0);
        check(5, 999, 0);
        step(1, 1, 0);
        check(5, 999, 0);
        rst_n = 0;
        step(1, 1, 1);
        check(0, 0, 0);
        $display("PASS tb_reaction_core");
        $finish;
    end
endmodule
