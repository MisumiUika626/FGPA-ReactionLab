module reaction_core #(
    parameter integer CLK_FREQ = 50_000_000
)(
    input wire clk, rst_n, start_pulse, stop_pulse, clear_pulse,
    output reg [2:0] test_state,
    output reg [9:0] reaction_time,
    output reg save_pulse,
    output wire stimulus_led
);
    localparam integer CLOCKS_PER_MS = CLK_FREQ / 1000;
    localparam [2:0] IDLE = 3'd0, WAIT = 3'd1, TIMING = 3'd2,
                     RESULT = 3'd3, FOUL = 3'd4, TIMEOUT = 3'd5;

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

    reg [counter_width(CLOCKS_PER_MS)-1:0] ms_clock;
    reg [12:0] wait_ms;
    reg [15:0] random_state;
    wire ms_elapsed = (ms_clock == CLOCKS_PER_MS - 1);

    assign stimulus_led = (test_state == TIMING);

    // LFSR 持续运行，Start 采样时刻决定本轮等待秒数。
    always @(posedge clk) begin
        if (!rst_n)
            random_state <= 16'h0001;
        else
            random_state <= {random_state[14:0],
                             random_state[15] ^ random_state[13] ^
                             random_state[12] ^ random_state[10]};
    end

    always @(posedge clk) begin
        save_pulse <= 1'b0;
        if (!rst_n || clear_pulse) begin
            test_state <= IDLE;
            reaction_time <= 10'd0;
            ms_clock <= 0;
            wait_ms <= 13'd0;
        end else begin
            case (test_state)
                IDLE: begin
                    if (start_pulse && !stop_pulse) begin
                        test_state <= WAIT;
                        // 将非零 LFSR 空间近似等分成六段，避免取余后串联乘法。
                        if (random_state <= 16'd10922) wait_ms <= 13'd1000;
                        else if (random_state <= 16'd21845) wait_ms <= 13'd2000;
                        else if (random_state <= 16'd32767) wait_ms <= 13'd3000;
                        else if (random_state <= 16'd43690) wait_ms <= 13'd4000;
                        else if (random_state <= 16'd54612) wait_ms <= 13'd5000;
                        else wait_ms <= 13'd6000;
                    end
                end
                WAIT: begin
                    if (stop_pulse) begin
                        test_state <= FOUL;
                    end else if (ms_elapsed) begin
                        ms_clock <= 0;
                        if (wait_ms == 13'd1)
                            test_state <= TIMING;
                        else
                            wait_ms <= wait_ms - 1'b1;
                    end else begin
                        ms_clock <= ms_clock + 1'b1;
                    end
                end
                TIMING: begin
                    // 截止沿优先超时；成绩包括当前沿刚满的一毫秒。
                    if (ms_elapsed && reaction_time == 10'd998) begin
                        reaction_time <= 10'd999;
                        test_state <= TIMEOUT;
                    end else begin
                        if (ms_elapsed) begin
                            ms_clock <= 0;
                            reaction_time <= reaction_time + 1'b1;
                        end else begin
                            ms_clock <= ms_clock + 1'b1;
                        end
                        if (stop_pulse) begin
                            test_state <= RESULT;
                            save_pulse <= 1'b1;
                        end
                    end
                end
                RESULT, FOUL, TIMEOUT: begin end
                default: begin
                    test_state <= IDLE;
                    reaction_time <= 10'd0;
                    ms_clock <= 0;
                    wait_ms <= 13'd0;
                end
            endcase
        end
    end
endmodule
