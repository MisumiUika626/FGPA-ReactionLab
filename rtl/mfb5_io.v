module mfb5_scan #(parameter integer CLK_FREQ = 50_000_000)(
    input wire clk, rst_n,
    input wire [55:0] frame,
    output reg [6:0] segments,
    output reg [7:0] digits
);
    // 每位 1 ms，每帧锁存一次。先关位选，再更新段线，下一拍点亮。
    reg [15:0] phase;
    reg [2:0] pos;
    reg [55:0] snapshot;
    always @(posedge clk) begin
        if (!rst_n) begin
            phase <= 0;
            pos <= 0;
            digits <= 0;
            segments <= 0;
            snapshot <= 0;
        end else if (phase == CLK_FREQ/1000 - 1) begin
            digits <= 0;
            phase <= 0;
            pos <= pos + 1'b1;
        end else begin
            phase <= phase + 1'b1;
            if (phase == 0) begin
                if (pos == 0) snapshot <= frame;
                segments <= pos == 0 ? frame[6:0] : snapshot[pos*7 +: 7];
            end else digits <= 8'b1 << pos;
        end
    end
endmodule

module mfb5_audio #(parameter integer CLK_FREQ = 50_000_000)(
    input wire clk, rst_n, clear, start, done, foul, timeout, win,
    output wire speaker
);
    localparam SILENT=0, READY=1, ERROR_TONE=2, FINISH=3, UP=4, DOWN=5;
    reg [2:0] tune;
    reg prev_done;
    reg [8:0] elapsed;
    reg [15:0] sub_ms;
    reg [16:0] divider;
    reg tone;
    reg [16:0] half_period;
    localparam integer LOW_COUNT=CLK_FREQ/500, MID_COUNT=CLK_FREQ/1000, HIGH_COUNT=CLK_FREQ/2000;
    localparam [16:0] LOW=LOW_COUNT[16:0], MID=MID_COUNT[16:0], HIGH=HIGH_COUNT[16:0];
    // 音符间留空，准备音在最短随机等待结束前停止。
    always @(*) begin
        half_period = 0;
        case (tune)
            READY: if (elapsed < 70) half_period = MID;
            ERROR_TONE: if (elapsed < 350) half_period = LOW;
            FINISH: if (elapsed < 70 || (elapsed >= 120 && elapsed < 190))
                        half_period = HIGH;
            UP, DOWN: begin
                if (elapsed < 90) half_period = tune == UP ? LOW : HIGH;
                else if (elapsed >= 110 && elapsed < 200) half_period = MID;
                else if (elapsed >= 220 && elapsed < 340) half_period = tune == UP ? HIGH : LOW;
            end
            default: half_period = 0;
        endcase
    end
    always @(posedge clk) begin
        prev_done <= done;
        if (!rst_n || clear) begin
            tune <= SILENT;
            elapsed <= 0;
            sub_ms <= 0;
            prev_done <= 0;
        end else if (start || (done && !prev_done)) begin
            tune <= start ? READY : foul ? ERROR_TONE : timeout ? DOWN : win ? UP : FINISH;
            elapsed <= 0;
            sub_ms <= 0;
        end else if (tune != SILENT) begin
            if (sub_ms == CLK_FREQ/1000-1) begin
                sub_ms <= 0;
                if (elapsed == 349) tune <= SILENT;
                else elapsed <= elapsed + 1'b1;
            end else sub_ms <= sub_ms + 1'b1;
        end
        if (!rst_n || clear || half_period == 0 || start || (done && !prev_done)) begin
            divider <= 0;
            tone <= 0;
        end else if (divider >= half_period - 1'b1) begin
            divider <= 0;
            tone <= !tone;
        end else divider <= divider + 1'b1;
    end
    assign speaker = tone && half_period != 0;
endmodule
