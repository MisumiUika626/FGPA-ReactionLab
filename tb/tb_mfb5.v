`timescale 1ns/1ps
module tb_mfb5;
    reg clk=0, reset=1, dual=0, start=0, clear=0, mode=0, l=0, r=0;
    always #5 clk = !clk;
    wire [6:0] seg;
    wire [7:0] digits;
    wire left_led, right_led, light, audio;
    reaction_timer_top #(.CLK_FREQ(10000)) dut(clk,reset,dual,start,clear,mode,l,r,
        seg,digits,left_led,right_led,light,audio);
    task check;
        input ok;
        input [511:0] msg;
        if (ok !== 1'b1) begin
            $display("FAIL %0s",msg);
            $stop;
        end
    endtask
    task cycles;
        input integer n;
        repeat(n) @(negedge clk);
    endtask
    task prepare;
        begin
            l=0; r=0; clear=1; cycles(240); clear=0; cycles(40);
            check(!dut.done && dut.dual==dual && !audio,"clear and select");
            start=1; cycles(240); start=0;
            check(dut.state_r==1 && dut.right_frame==0 && dut.left_frame==0,"blank wait");
            check(dut.audio.tune==1,"ready tone");
        end
    endtask
    task go;
        begin
            prepare;
            wait(light===1'b1);
            cycles(1);
            check(!audio && dut.audio.tune==0,"silent stimulus");
            if (dual) check(dut.light_l && dut.light_r,"shared start");
        end
    endtask
    reg [7:0] seen=0;
    integer edges=0;
    always @(posedge audio) edges=edges+1;
    always @(negedge clk) if (dut.rst_n && digits!=0) begin
        check((digits & (digits-1))==0,"one-hot scan");
        seen = seen | digits;
    end
    initial begin
        cycles(10); reset=0; cycles(100);
        check(dut.left_frame[20:0]=={3{7'd1}} && seen==255,"empty average and scan");
        go;
        cycles(1830); r=1; cycles(25);
        check(dut.avg_valid && dut.game.avg==183 && dut.right_frame[27:21]==7'b1110111,"single A");
        check(dut.audio.tune==3 && light===1'bz && edges>0,"finish tone");
        check(dut.display_ctrl.grade(0)==7'b1011011 && dut.display_ctrl.grade(165)==7'b1011011 && dut.display_ctrl.grade(998)==7'b0111101,"grade endpoints and 165 ms");
        check(dut.display_ctrl.grade(169)==7'b1011011 && dut.display_ctrl.grade(170)==7'b1110111 &&
              dut.display_ctrl.grade(199)==7'b1110111 && dut.display_ctrl.grade(200)==7'b0011111 &&
              dut.display_ctrl.grade(229)==7'b0011111 && dut.display_ctrl.grade(230)==7'b1001110 &&
              dut.display_ctrl.grade(269)==7'b1001110 && dut.display_ctrl.grade(270)==7'b0111101,"grade limits");
        mode=1; cycles(240); mode=0; cycles(40);
        check(dut.right_frame[27:21]==0 && dut.game.right_ui.mode==1,"hide grade in history");
        dual=1; go;
        dual=0; cycles(1500); l=1; cycles(500); r=1; cycles(10);
        check(dut.time_l==150 && dut.time_r==200 && dut.dual,"locked times and mode");
        check(left_led===0 && right_led===1 && dut.audio.tune==4,"left wins");
        check(dut.game.avg==183 && dut.game.right_ui.count==1,"history isolation");
        dual=1; go; r=1; cycles(50); l=1; cycles(10);
        check(left_led===1 && right_led===0,"right wins");
        go; l=1; r=1; cycles(10);
        check(left_led===0 && right_led===0 && dut.time_l==dut.time_r,"tie");
        prepare; l=1; cycles(10);
        check(dut.foul_l && right_led===0 && left_led===1 && dut.audio.tune==2,"left foul");
        cycles(61000); check(light===1'bz && dut.state_r==0,"cancel opponent");
        prepare; r=1; cycles(10);
        check(dut.foul_r && left_led===0 && right_led===1,"right foul");
        prepare; l=1; r=1; cycles(10);
        check(dut.foul_l && dut.foul_r && left_led===1 && right_led===1,"double foul");
        go; r=1; cycles(10000);
        check(dut.time_l==999 && right_led===0 && left_led===1 && dut.audio.tune==5,"timeout");
        go; cycles(10000);
        check(dut.time_r==999 && left_led===1 && right_led===1,"double timeout");
        dual=0; prepare; clear=1; cycles(230); clear=0; cycles(40);
        mode=1; cycles(240); mode=0;
        check(dut.game.right_ui.view_val==183 && dut.game.right_ui.count==1 && dut.game.avg==183,"return history");
        reset=1; cycles(10);
        check(!dut.avg_valid && dut.game.right_ui.count==0 && !audio,"reset clears");
        $display("PASS tb_mfb5");
        $finish;
    end
    initial begin
        #8000000;
        $display("FAIL board watchdog");
        $stop;
    end
endmodule
