// 最近十次有效成绩，最大和 9980。逐位除法在保存后 14 拍完成。
module recent_average(
    input wire clk, rst_n, save,
    input wire [9:0] score,
    output reg [9:0] average,
    output wire valid
);
    reg [9:0] entries [0:9];
    reg [3:0] index, count, remaining;
    reg [13:0] total, dividend;
    reg [4:0] remainder;
    reg [9:0] quotient;
    wire [13:0] next_total = total + {4'b0,score}
                            - (count == 10 ? {4'b0,entries[index]} : 14'd0);
    wire [4:0] trial = {remainder[3:0],dividend[13]};
    wire take = trial >= {1'b0,count};
    assign valid = count != 0 && remaining == 0;

    always @(posedge clk) begin
        if (!rst_n) begin
            index <= 0;
            count <= 0;
            total <= 0;
            remaining <= 0;
            average <= 0;
            dividend <= 0;
            remainder <= 0;
            quotient <= 0;
        end else if (save) begin
            entries[index] <= score;
            index <= index == 9 ? 4'd0 : index + 1'b1;
            if (count < 10) count <= count + 1'b1;
            total <= next_total;
            dividend <= next_total;
            remaining <= 14;
            remainder <= 0;
            quotient <= 0;
        end else if (remaining != 0) begin
            remaining <= remaining - 1'b1;
            dividend <= {dividend[12:0],1'b0};
            remainder <= take ? trial - {1'b0,count} : trial;
            quotient <= {quotient[8:0],take};
            if (remaining == 1) average <= {quotient[8:0],take};
        end
    end
endmodule
