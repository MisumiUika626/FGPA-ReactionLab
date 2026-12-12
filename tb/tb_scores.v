`timescale 1ns/1ps
module tb_scores;
    reg clk=0, rst_n=0, save=0;
    reg [9:0] score=0;
    wire [9:0] avg;
    wire valid;
    wire [20:0] segments;
    always #5 clk=!clk;
    recent_average stats(clk,rst_n,save,score,avg,valid);
    reaction_peripheral ui(
        .clk(clk), .rst_n(rst_n), .key_start(1'b0), .key_stop(1'b0),
        .key_mode(1'b0), .key_clear(1'b0), .test_state(3'd3),
        .reaction_time(score), .save_pulse(1'b0), .display_segments(segments),
        .start_pulse(), .stop_pulse(), .clear_pulse()
    );
    reg [6:0] codes[0:9];
    integer i, j, total, history[0:39];
    initial begin
        {codes[0],codes[1],codes[2],codes[3],codes[4]} =
            35'b1111110_0110000_1101101_1111001_0110011;
        {codes[5],codes[6],codes[7],codes[8],codes[9]} =
            35'b1011011_1011111_1110000_1111111_1111011;
        repeat(3) @(negedge clk);
        rst_n=1;
        for (i=0;i<1000;i=i+1) begin
            score=i;
            @(negedge clk);
            if (segments !== {codes[i/100],codes[(i/10)%10],codes[i%10]}) begin
                $display("FAIL decimal %d",i);
                $stop;
            end
        end
        for (i=0;i<40;i=i+1) begin
            history[i] = i<10 ? 998 : i<20 ? 0 : (i*317)%999;
            score=history[i];
            save=1;
            @(negedge clk);
            save=0;
            total=0;
            for (j=i;j>=0 && j>i-10;j=j-1) total=total+history[j];
            repeat(14) @(negedge clk);
            if (valid!==1'b1 || avg!==(total/(i<10 ? i+1 : 10))) begin
                $display("FAIL average %d got %d sum %d",i,avg,total);
                $stop;
            end
        end
        $display("PASS tb_scores");
        $finish;
    end
endmodule
