// reaction_peripheral.v
// B 负责模块：按键处理、模式切换、历史与统计、显示驱动
// 当前版本：第 1 步——按键同步与事件生成（其余功能后续追加）

module reaction_peripheral #(
    parameter CLK_FREQ = 50_000_000
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        key_start,      // 高电平表示按下
    input  wire        key_stop,
    input  wire        key_clear,
    input  wire        key_mode,
    output wire        start_pulse,    // 单拍高脉冲，送给 core
    output wire        stop_pulse,
    output wire        clear_pulse,
    input  wire [2:0]  test_state,     // core 状态，待第 2 步使用
    input  wire [9:0]  reaction_time,  // 待第 4 步使用
    input  wire        save_pulse,     // 待第 3 步使用
    output wire [20:0] display_segments
);

    localparam integer TICK_DIV = CLK_FREQ / 1000;  // 1 ms 节拍分频系数
    localparam integer DB_MS    = 20;               // 普通按键确认 20 ms
    localparam integer REL_MS   = 2;                // Stop 释放确认 2 ms

    // ------------------------------------------------------------------
    // 1 ms 节拍：计数器以主时钟自增，计满产生一个时钟周期宽的 tick
    // ------------------------------------------------------------------
    reg  [15:0] tick_cnt;
    wire        tick = (tick_cnt == TICK_DIV - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)      tick_cnt <= 16'd0;
        else if (tick)   tick_cnt <= 16'd0;
        else             tick_cnt <= tick_cnt + 1'b1;
    end

    // ------------------------------------------------------------------
    // 按键两级同步，消除亚稳态
    // ------------------------------------------------------------------
    reg [3:0] key_s1, key_s2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            key_s1 <= 4'd0;
            key_s2 <= 4'd0;
        end else begin
            key_s1 <= {key_stop, key_mode, key_clear, key_start};
            key_s2 <= key_s1;
        end
    end

    // ------------------------------------------------------------------
    // Start / Clear / Mode：连续 20 ms 采样为高才确认，松开前不再重复触发
    // ------------------------------------------------------------------
    reg [4:0] cnt_start, cnt_clear, cnt_mode;
    reg       hold_start, hold_clear, hold_mode;
    reg       p_start, p_clear, p_mode;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_start <= 5'd0; hold_start <= 1'b0; p_start <= 1'b0;
        end else begin
            p_start <= 1'b0;
            if (tick) begin
                if (key_s2[0]) begin
                    if (!hold_start) begin
                        if (cnt_start == DB_MS - 1) begin
                            hold_start <= 1'b1; p_start <= 1'b1; cnt_start <= 5'd0;
                        end else begin
                            cnt_start <= cnt_start + 1'b1;
                        end
                    end
                end else begin
                    hold_start <= 1'b0; cnt_start <= 5'd0;
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_clear <= 5'd0; hold_clear <= 1'b0; p_clear <= 1'b0;
        end else begin
            p_clear <= 1'b0;
            if (tick) begin
                if (key_s2[1]) begin
                    if (!hold_clear) begin
                        if (cnt_clear == DB_MS - 1) begin
                            hold_clear <= 1'b1; p_clear <= 1'b1; cnt_clear <= 5'd0;
                        end else begin
                            cnt_clear <= cnt_clear + 1'b1;
                        end
                    end
                end else begin
                    hold_clear <= 1'b0; cnt_clear <= 5'd0;
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_mode <= 5'd0; hold_mode <= 1'b0; p_mode <= 1'b0;
        end else begin
            p_mode <= 1'b0;
            if (tick) begin
                if (key_s2[2]) begin
                    if (!hold_mode) begin
                        if (cnt_mode == DB_MS - 1) begin
                            hold_mode <= 1'b1; p_mode <= 1'b1; cnt_mode <= 5'd0;
                        end else begin
                            cnt_mode <= cnt_mode + 1'b1;
                        end
                    end
                end else begin
                    hold_mode <= 1'b0; cnt_mode <= 5'd0;
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // Stop：看到按下立刻产生脉冲，不做几十毫秒确认；
    // 按下后锁定，等松开并稳定 2 ms 才重新使能，避免一次按下发多个脉冲
    // ------------------------------------------------------------------
    reg       stop_lock;
    reg [1:0] rel_cnt;
    reg       p_stop;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stop_lock <= 1'b0; rel_cnt <= 2'd0; p_stop <= 1'b0;
        end else begin
            p_stop <= 1'b0;
            if (tick) begin
                if (!stop_lock) begin
                    rel_cnt <= 2'd0;
                    if (key_s2[3]) begin
                        stop_lock <= 1'b1;
                        p_stop    <= 1'b1;
                    end
                end else begin
                    if (!key_s2[3]) begin
                        if (rel_cnt == REL_MS - 1) begin
                            stop_lock <= 1'b0; rel_cnt <= 2'd0;
                        end else begin
                            rel_cnt <= rel_cnt + 1'b1;
                        end
                    end else begin
                        rel_cnt <= 2'd0;
                    end
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // 事件输出（第 2 步加入模式门控：查询模式不外发 Start/Stop）
    // ------------------------------------------------------------------
    assign start_pulse = p_start;
    assign stop_pulse  = p_stop;
    assign clear_pulse = p_clear;

    // 显示暂时固定为 000，第 4 步替换为真正的译码
    assign display_segments = {7'b1111110, 7'b1111110, 7'b1111110};

    // p_mode 在第 2 步接入模式状态机，此处保留避免悬空
    wire unused_mode = p_mode;

endmodule
