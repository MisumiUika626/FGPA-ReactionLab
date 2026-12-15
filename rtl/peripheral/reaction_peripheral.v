// reaction_peripheral.v
// B 负责模块：按键处理、模式切换、历史与统计、显示驱动
// 当前版本：第 3、4 步——历史记录 + 最值统计 + 段码显示

module reaction_peripheral #(
    parameter CLK_FREQ = 50_000_000
)(
    input  wire        clk,
    input  wire        rst_n,          // 同步低有效
    input  wire        key_start,      // 高电平表示按下
    input  wire        key_stop,
    input  wire        key_clear,
    input  wire        key_mode,
    output wire        start_pulse,    // 单拍高脉冲，送给 core
    output wire        stop_pulse,
    output wire        clear_pulse,
    input  wire [2:0]  test_state,     // core 状态
    input  wire [9:0]  reaction_time,  // 当前/最终成绩
    input  wire        save_pulse,     // 有效成绩保存事件
    output wire [20:0] display_segments
);

    localparam integer TICK_DIV = CLK_FREQ / 1000;  // 1 ms 节拍分频系数
    localparam integer DB_MS    = 20;               // 普通按键确认 20 ms
    localparam integer REL_MS   = 2;                // Stop 释放确认 2 ms
    localparam integer RELEASE_CLOCKS = REL_MS * TICK_DIV;

    function integer counter_width;
        input integer limit;
        begin
            counter_width = 1;
            while (limit > 2) begin
                limit = (limit + 1) / 2;
                counter_width = counter_width + 1;
            end
        end
    endfunction

    // 四模式编码
    localparam [1:0] M_TEST = 2'd0,
                     M_HIST = 2'd1,
                     M_MIN  = 2'd2,
                     M_MAX  = 2'd3;

    // core 状态编码
    localparam [2:0] S_IDLE = 3'b000,
                     S_WAIT = 3'b001,
                     S_TIME = 3'b010,
                     S_RSLT = 3'b011,
                     S_FOUL = 3'b100,
                     S_TMO  = 3'b101;

    // 段码常量（每段 {a,b,c,d,e,f,g}，段线高有效）
    localparam [6:0] SEG_BLANK = 7'b0000000;  // 全灭
    localparam [6:0] SEG_DASH  = 7'b0000001;  // 只要 g，一根横线
    localparam [6:0] SEG_E     = 7'b1001111;
    localparam [6:0] SEG_R     = 7'b0000101;  // 近似的小写 r

    // 单个数字的段码译码
    function [6:0] seg7;
        input [3:0] d;
        begin
            case (d)
                4'd0: seg7 = 7'b1111110;
                4'd1: seg7 = 7'b0110000;
                4'd2: seg7 = 7'b1101101;
                4'd3: seg7 = 7'b1111001;
                4'd4: seg7 = 7'b0110011;
                4'd5: seg7 = 7'b1011011;
                4'd6: seg7 = 7'b1011111;
                4'd7: seg7 = 7'b1110000;
                4'd8: seg7 = 7'b1111111;
                4'd9: seg7 = 7'b1111011;
                default: seg7 = SEG_BLANK;
            endcase
        end
    endfunction

    // ------------------------------------------------------------------
    // 1 ms 节拍
    // ------------------------------------------------------------------
    reg [counter_width(TICK_DIV)-1:0] tick_cnt;
    wire        tick = (tick_cnt == TICK_DIV - 1);

    always @(posedge clk) begin
        if (!rst_n)      tick_cnt <= 0;
        else if (tick)   tick_cnt <= 0;
        else             tick_cnt <= tick_cnt + 1'b1;
    end

    // ------------------------------------------------------------------
    // 按键两级同步
    // ------------------------------------------------------------------
    reg [3:0] key_s1, key_s2;

    always @(posedge clk) begin
        if (!rst_n) begin
            key_s1 <= 4'd0;
            key_s2 <= 4'd0;
        end else begin
            key_s1 <= {key_mode, key_clear, key_stop, key_start};
            key_s2 <= key_s1;
        end
    end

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

    always @(posedge clk) begin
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

    always @(posedge clk) begin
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

    always @(posedge clk) begin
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
    reg stop_lock;
    reg [counter_width(RELEASE_CLOCKS)-1:0] rel_cnt;
    wire p_stop = k_stop && !stop_lock;

    always @(posedge clk) begin
        if (!rst_n) begin
            stop_lock <= 1'b0;
            rel_cnt <= 0;
        end else if (k_stop) begin
            stop_lock <= 1'b1;
            rel_cnt <= 0;
        end else if (stop_lock) begin
            if (rel_cnt == RELEASE_CLOCKS - 1) begin
                stop_lock <= 1'b0;
                rel_cnt <= 0;
            end else begin
                rel_cnt <= rel_cnt + 1'b1;
            end
        end
    end

    reg [1:0] mode;
    wire core_in_run = (test_state == S_WAIT) || (test_state == S_TIME);
    // Mode 与 Start 同拍时只接收 Mode；Start 被采样后核心立即进入 WAIT。
    wire mode_event = p_mode && !core_in_run && !p_clear;

    // ------------------------------------------------------------------
    // 模式状态机：TEST -> HISTORY -> MIN -> MAX -> TEST
    // ------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            mode <= M_TEST;
        end else if (p_clear) begin
            mode <= M_TEST;
        end else if (mode_event) begin
            case (mode)
                M_TEST: mode <= M_HIST;
                M_HIST: mode <= M_MIN;
                M_MIN : mode <= M_MAX;
                default: mode <= M_TEST;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // 历史成绩环形缓冲：hist[] 存放成绩，head 指向最新一条
    // 索引 0 = 最新，写满 10 条后覆盖最旧
    // ------------------------------------------------------------------
    reg [9:0] hist [0:9];
    reg [3:0] head;
    reg [3:0] count;

    // 最值统计（全局复位以来所有有效成绩）
    reg [9:0] vmin, vmax;
    reg       have;

    integer i;

    always @(posedge clk) begin
        if (!rst_n) begin
            head  <= 4'd0;
            count <= 4'd0;
            vmin  <= 10'd0;
            vmax  <= 10'd0;
            have  <= 1'b0;
            for (i = 0; i < 10; i = i + 1)
                hist[i] <= 10'd0;
        end else if (save_pulse) begin
            // ---- 存历史 ----
            if (count == 4'd0) begin
                hist[0] <= reaction_time;
                head    <= 4'd0;
                count   <= 4'd1;
            end else begin
                head <= (head == 4'd9) ? 4'd0 : (head + 1'b1);
                hist[(head == 4'd9) ? 4'd0 : (head + 1'b1)] <= reaction_time;
                if (count != 4'd10)
                    count <= count + 1'b1;
            end
            // ---- 更新最值 ----
            if (!have) begin
                vmin <= reaction_time;
                vmax <= reaction_time;
                have <= 1'b1;
            end else begin
                if (reaction_time < vmin) vmin <= reaction_time;
                if (reaction_time > vmax) vmax <= reaction_time;
            end
        end
    end

    // ------------------------------------------------------------------
    // 历史浏览索引：只在 HISTORY 模式下有效，0 = 最新
    // ------------------------------------------------------------------
    reg [3:0] view_idx;

    always @(posedge clk) begin
        if (!rst_n) begin
            view_idx <= 4'd0;
        end else if (mode != M_HIST || p_clear || mode_event) begin
            view_idx <= 4'd0;                    // 进入/离开 HISTORY 都回到最新
        end else if (p_start) begin
            if (view_idx != 4'd0)                // Start 看较新，到顶饱和
                view_idx <= view_idx - 1'b1;
        end else if (p_stop) begin
            if ((view_idx + 1'b1) < count)       // Stop 看较旧，到底饱和
                view_idx <= view_idx + 1'b1;
        end
    end

    wire [4:0] view_addr5 = {1'b0, head} + 5'd10 - {1'b0, view_idx};
    wire [3:0] view_sel   = (head >= view_idx) ? (head - view_idx) : view_addr5[3:0];

    wire [9:0] view_val = hist[view_sel];
    wire       view_ok  = (view_idx < count);

    // ------------------------------------------------------------------
    // 选择要送到数码管上的数值
    // ------------------------------------------------------------------
    reg [9:0] show_val;
    reg       show_blank, show_dash, show_err;

    always @(*) begin
        show_val   = 10'd0;
        show_blank = 1'b0;
        show_dash  = 1'b0;
        show_err   = 1'b0;
        case (mode)
            M_HIST: begin
                if (view_ok) show_val = view_val;
                else         show_dash = 1'b1;
            end
            M_MIN: begin
                if (have) show_val = vmin;
                else      show_dash = 1'b1;
            end
            M_MAX: begin
                if (have) show_val = vmax;
                else      show_dash = 1'b1;
            end
            default: begin
                case (test_state)
                    S_WAIT: show_blank = 1'b1;          // 等待期间全灭
                    S_FOUL: show_err   = 1'b1;          // 犯规显示 Err
                    default: show_val  = reaction_time; // IDLE/计时/成绩/超时
                endcase
            end
        endcase
    end

    // 0..999 内，乘 205 后右移 11 位等价于整除 10；
    // 乘 41 后右移 12 位等价于整除 100。两路并行，避免级联除法。
    wire [17:0] product10 = show_val * 8'd205;
    wire [15:0] product100 = show_val * 6'd41;
    wire [3:0] d100 = product100[15:12];
    // 已知余数在 0..9，模 16 的低四位足以还原每一位。
    wire [3:0] d10 = product10[14:11] - d100 * 4'd10;
    wire [3:0] d1 = show_val[3:0] - product10[14:11] * 4'd10;

    reg [20:0] disp;

    always @(*) begin
        if (show_blank)
            disp = {SEG_BLANK, SEG_BLANK, SEG_BLANK};
        else if (show_err)
            disp = {SEG_E, SEG_R, SEG_R};
        else if (show_dash)
            disp = {SEG_DASH, SEG_DASH, SEG_DASH};
        else
            disp = {seg7(d100), seg7(d10), seg7(d1)};
    end

    // ------------------------------------------------------------------
    // 输出
    // ------------------------------------------------------------------
    assign start_pulse      = p_start && (mode == M_TEST) && (test_state == S_IDLE)
                               && !k_stop && !stop_lock && !p_clear && !mode_event;
    assign stop_pulse       = p_stop && (mode == M_TEST) && !p_clear && !mode_event;
    assign clear_pulse      = p_clear;
    assign display_segments = disp;

endmodule
