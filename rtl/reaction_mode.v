// 同步开关输入，仅在复位或清除时更新玩法。
module reaction_mode(
    input wire clk, sw_reset, sw_dual, clear,
    output wire rst_n,
    output reg dual
);
    reg [2:0] reset_sync = 0;
    reg [1:0] dual_sync = 0;
    always @(posedge clk) begin
        reset_sync <= {reset_sync[1:0],!sw_reset};
        dual_sync <= {dual_sync[0],sw_dual};
    end
    assign rst_n = reset_sync[2];
    // Clear 时采样玩法，防止拨动开关改变进行中的比赛。
    always @(posedge clk) begin
        if (!rst_n || clear) dual <= dual_sync[1];
    end
endmodule
