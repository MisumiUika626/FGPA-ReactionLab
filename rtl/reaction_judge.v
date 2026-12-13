// 根据两路终态和成绩决定胜负、刺激灯及声音事件。
module reaction_judge(
    input wire dual, foul_l, foul_r, light_l, light_r,
    input wire [2:0] state_l, state_r,
    input wire [9:0] time_l, time_r,
    output wire done, foul, timeout, win,
    output wire led_left, led_right, stimulus
);
    localparam RESULT=3, TIMEOUT=5;
    assign foul = foul_r || (dual && foul_l);
    assign done = foul || (state_r >= RESULT && (!dual || state_l >= RESULT));
    // 三态灯：高红、低绿、高阻灭。平局双绿，双方无效双红。
    wire left_wins = foul_r ? !foul_l : (!foul_l && time_l < time_r);
    wire right_wins = foul_l ? !foul_r : (!foul_r && time_r < time_l);
    wire invalid = (foul_l && foul_r) || (state_l == TIMEOUT && state_r == TIMEOUT);
    assign led_left = dual && done ? (invalid || right_wins) : 1'bz;
    assign led_right = dual && done ? (invalid || left_wins) : 1'bz;
    assign stimulus = !foul && (light_r || (dual && light_l)) ? 1'b1 : 1'bz;

    assign timeout = state_r == TIMEOUT || (dual && state_l == TIMEOUT);
    assign win = dual && (left_wins || right_wins);
endmodule
