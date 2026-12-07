module servo_pwm #(
    parameter MIN_W = 30_000,
    parameter DEG_W = 500
)(
    input  wire       clk,
    input  wire [7:0] angle,       // 0..180
    output wire       pwm
);
    reg  [19:0] cnt = 20'd0;
    wire [19:0] width = MIN_W + angle * DEG_W;
    always @(posedge clk)
        cnt <= (cnt == 20'd999_999) ? 20'd0 : cnt + 1'b1;
    assign pwm = (cnt < width);
endmodule