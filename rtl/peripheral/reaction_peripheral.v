// reaction_peripheral.v
// B 负责模块：按键处理、模式切换、历史与统计、显示驱动
// 当前版本：第 2 步——按键事件 + 四模式状态机与门控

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
    input  wire [2:0]  test_state,     // core 状态
    input  wire [9:0]  reaction_time,  // 待第 4 步使用
    input  wire        save_pulse,     // 待第 3 步使用
    output wire [20:0] display_segments
);

    localparam integer TICK_DIV = CLK_FREQ / 1000;  // 1 ms 节拍分频系数
    localparam integer DB_MS    = 20;               // 普通按键确认 20 ms
    localparam integer REL_MS   = 2;                // Stop 释放确认 2 ms
    localparam integer SW_HOLD  = 4;                // Start 发出后的等待窗口（时钟数）

    // 四模式编码
    localparam [1:0] M_TEST = 2'd0,
                     M_HIST = 2'd1,
                     M_MIN  = 2'd2,
                     M_MAX  = 2'd3;

    // core 状态编码（与接口规范一致）
    localparam [2:0] S_IDLE = 3'b000,
                     S_WAIT = 3'b001,
                     S_TIME = 3'b010;

    // ------------------------------------------------------------------
    // 1 ms 节拍
    // ------------------------------------------------------------------
    reg  [15:0] tick_cnt;
    wire        tick = (tick_cnt == TICK_DIV - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)      tick_cnt <= 16'd0;
        else if (tick)   tick_cnt <= 16'd0;
        else             tick_cnt <= tick_cnt + 1'b1;
    end

    // ------------------------------------------------------------------
    // 按键两级同步
    // ------------------------------------------------------------------
    reg [3:0] key_s1, key_s2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            key_s1 <= 4'd0;
            key_s2 <= 4'd0;
        end else begin
            key_s1 <= {key_mode, key_clear, key_stop, key_start};
            key_s2 <= key_s1;
        end
    end

    // 同步后按位取名字，顺序与上面的拼接一致
    wire k_start = key_s2[0];
    wire k_stop  = key_s2[1];
    wire k_clear = key_s2[2];
    wire k_mode  = key_s2[3];

    // ------------------------------------------------------------------
    // Start / Clear / Mode：连续 20 ms 为高才确认，按住不重复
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
                if (k_start) begin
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
                if (k_clear) begin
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
                if (k_mode) begin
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
    // Stop：边沿立刻产生脉冲；按下后锁定，松开稳定 2 ms 才重新使能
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
                    if (k_stop) begin
                        stop_lock <= 1'b1;
                        p_stop    <= 1'b1;
                    end
                end else begin
                    if (!k_stop) begin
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
    // Start 已发出、core 还没进 WAIT 的窗口
    // 窗口内禁止切模式，避免 Start 与模式切换打架；
    // 但窗口最多持续 SW_HOLD 个时钟，不会永久挂死
    // ------------------------------------------------------------------
    reg [3:0] sw_wait;
    reg [1:0] mode;     // 当前模式，先声明，后面多处要用

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sw_wait <= 4'd0;
        end else if (p_start && (mode == M_TEST)) begin
            sw_wait <= SW_HOLD;
        end else if (sw_wait != 4'd0) begin
            if (test_state == S_WAIT) sw_wait <= 4'd0;  // core 已接收
            else                      sw_wait <= sw_wait - 1'b1;
        end
    end

    // 测试正在跑（WAIT / TIMING）或 Start 尚未落地时，禁止切模式
    wire core_in_run    = (test_state == S_WAIT) || (test_state == S_TIME);
    wire start_pending  = (sw_wait != 4'd0);
    wire mode_switch_ok = !core_in_run && !start_pending;

    // ------------------------------------------------------------------
    // 模式状态机：TEST -> HISTORY -> MIN -> MAX -> TEST
    // Clear 优先级高于 Mode，任何时候都回 TEST
    // ------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mode <= M_TEST;
        end else if (p_clear) begin
            mode <= M_TEST;
        end else if (p_mode && mode_switch_ok) begin
            case (mode)
                M_TEST: mode <= M_HIST;
                M_HIST: mode <= M_MIN;
                M_MIN : mode <= M_MAX;
                default: mode <= M_TEST;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // 事件输出：只有 TEST 模式才向 core 发 Start / Stop，查询模式不发
    // ------------------------------------------------------------------
    assign start_pulse = p_start  && (mode == M_TEST);
    assign stop_pulse  = p_stop   && (mode == M_TEST);
    assign clear_pulse = p_clear;

    // 显示暂时固定为 000，第 4 步替换为真正的译码
    assign display_segments = {7'b1111110, 7'b1111110, 7'b1111110};

endmodule
