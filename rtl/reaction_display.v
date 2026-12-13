// 拼接左右显示内容，评级只用于本轮有效成绩。
module reaction_display(
    input wire clk, rst_n, dual, clear, start, key_mode,
    input wire foul_l, foul_r, avg_valid,
    input wire [2:0] state_l, state_r,
    input wire [9:0] time_l, time_r,
    input wire [20:0] display_l, display_r,
    output wire [27:0] left_frame, right_frame
);
    localparam WAITING=1, TIMING=2, RESULT=3;
    function [6:0] grade;
        input [9:0] score;
        begin
            if (score < 170) grade = 7'b1011011;      // S
            else if (score < 200) grade = 7'b1110111; // A
            else if (score < 230) grade = 7'b0011111; // b
            else if (score < 270) grade = 7'b1001110; // C
            else grade = 7'b0111101;                  // d
        end
    endfunction
    localparam [20:0] DASH = {3{7'b0000001}};
    assign left_frame = dual ?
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
    assign right_frame = {state_r == RESULT && !hide_grade ? grade(time_r) : 7'd0,
                               dual && foul_l && !foul_r ? DASH : display_r};
endmodule
