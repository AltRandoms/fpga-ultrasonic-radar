module buzzer #(
    parameter ACTIVE = 1,
    parameter INVERT = 0
)(
    input  wire       clk,         // 50 MHz
    input  wire       on,          // 1 = object detected
    input  wire [9:0] cm,          // distance to object
    output wire       out
);
    reg  [25:0] cnt  = 26'd0;      // beep rhythm counter
    reg  [13:0] tcnt = 14'd0;      // tone counter
    reg         tone = 1'b0;

    // time between beeps: 100 ms + 20 ms per cm
    wire [25:0] period = 26'd5_000_000 + cm[5:0] * 26'd1_000_000;

    always @(posedge clk) begin
        // 2 kHz tone for passive buzzers
        if (tcnt == 14'd12_499) begin tcnt <= 14'd0; tone <= ~tone; end
        else tcnt <= tcnt + 1'b1;

        // beep rhythm
        if (!on)               cnt <= 26'd0;
        else if (cnt >= period) cnt <= 26'd0;
        else                   cnt <= cnt + 1'b1;
    end

    wire beep = on && (cnt < 26'd3_750_000);        // 75 ms beep
    wire sig  = ACTIVE ? beep : (beep & tone);

    assign out = INVERT ? ~sig : sig;
endmodule