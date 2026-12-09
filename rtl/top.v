module top #(
    parameter integer CLK_FREQ = 50_000_000
)(
    input wire clk, rst_n,
    input wire key_start, key_stop, key_clear, key_mode,
    output wire stimulus_led,
    output wire [20:0] display_segments
);
    wire start_pulse, stop_pulse, clear_pulse, save_pulse;
    wire [2:0] test_state;
    wire [9:0] reaction_time;

    reaction_core #(.CLK_FREQ(CLK_FREQ)) core (
        .clk(clk), .rst_n(rst_n), .start_pulse(start_pulse),
        .stop_pulse(stop_pulse), .clear_pulse(clear_pulse),
        .test_state(test_state), .reaction_time(reaction_time),
        .save_pulse(save_pulse), .stimulus_led(stimulus_led)
    );

    reaction_peripheral #(.CLK_FREQ(CLK_FREQ)) peripheral (
        .clk(clk), .rst_n(rst_n), .key_start(key_start), .key_stop(key_stop),
        .key_clear(key_clear), .key_mode(key_mode), .start_pulse(start_pulse),
        .stop_pulse(stop_pulse), .clear_pulse(clear_pulse), .test_state(test_state),
        .reaction_time(reaction_time), .save_pulse(save_pulse),
        .display_segments(display_segments)
    );
endmodule
