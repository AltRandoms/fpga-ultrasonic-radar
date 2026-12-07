module lcd_radar #(
    parameter HALF = 25,             // SPI speed: 25 -> 1 MHz
    parameter CPOL = 0               // SPI mode: 0 or 1 (mode 3)
)(
    input  wire       clk,
    input  wire       rst,
    // radar line
    input  wire       draw_req,
    input  wire [7:0] d_ang,
    input  wire [9:0] d_cm,
    input  wire       d_hit,
    input  wire       d_bright,
    input  wire       d_move,      // object is moving (yellow blip)
    // info panel
    input  wire       info_req,
    input  wire [7:0] i_ang,
    input  wire [9:0] i_cm,
    input  wire       i_ok,
    input  wire       i_hit,
    input  wire [1:0] i_mode,      // 0 = SCAN, 1 = ALERT, 2 = LOCK, 3 = MOVE
    input  wire [6:0] i_objs,      // objects in the last sweep
    input  wire [9:0] i_near,      // nearest object (cm)
    input  wire [7:0] i_nang,      // ... and its angle
    input  wire       i_nok,       // nearest value is valid
    input  wire       i_motion,    // motion-only mode on
    output wire       ready,
    // LCD pins
    output wire       lcd_scl,
    output wire       lcd_sda,
    output reg        lcd_res = 1'b0,
    output wire       lcd_dc,
    output wire       lcd_cs
);

    localparam [15:0] C_BLACK   = 16'h0000;
    localparam [15:0] C_GRID    = 16'h0300;   // inner rings, angle lines
    localparam [15:0] C_GRID_HI = 16'h05E0;   // outer ring, base line
    localparam [15:0] C_TRAIL   = 16'h0120;   // area already scanned
    localparam [15:0] C_SWEEP   = 16'h07E0;   // current sweep line
    localparam [15:0] C_OBJ     = 16'hA000;   // behind object (current)
    localparam [15:0] C_OBJ_F   = 16'h4000;   // behind object (old)
    localparam [15:0] C_BLIP    = 16'hF800;   // object (current)
    localparam [15:0] C_BLIP_F  = 16'hC000;   // object (old)
    localparam [15:0] C_TXT     = 16'h07E0;   // bright text
    localparam [15:0] C_LABEL   = 16'h04A0;   // small labels
    localparam [15:0] C_YEL     = 16'hFFE0;
    localparam [15:0] C_RED     = 16'hF800;
    localparam [15:0] C_ORG     = 16'hFD20;   // orange (MOVE)
    localparam [15:0] C_MOVE    = 16'hFFE0;   // moving object (current)
    localparam [15:0] C_MOVE_F  = 16'h8400;   // moving object (old)

    reg        spi_start = 1'b0;
    reg        spi_dc    = 1'b0;
    reg  [7:0] spi_data  = 8'd0;
    wire       spi_busy;

    spi_tx #(.HALF(HALF), .CPOL(CPOL)) u_spi (
        .clk(clk), .start(spi_start), .dc_in(spi_dc), .din(spi_data),
        .busy(spi_busy), .sck(lcd_scl), .mosi(lcd_sda), .dc(lcd_dc), .cs(lcd_cs)
    );

    localparam T_CMD = 2'd0, T_DAT = 2'd1, T_DLY = 2'd2, T_END = 2'd3;

    function [9:0] rom;
        input [5:0] i;
        case (i)
            6'd0 : rom = {T_CMD, 8'h01};   // software reset
            6'd1 : rom = {T_DLY, 8'd150};
            6'd2 : rom = {T_CMD, 8'h11};   // sleep out
            6'd3 : rom = {T_DLY, 8'd255};
            6'd4 : rom = {T_CMD, 8'h3A};   // 16-bit color
            6'd5 : rom = {T_DAT, 8'h55};
            6'd6 : rom = {T_CMD, 8'h36};   // landscape
            6'd7 : rom = {T_DAT, 8'h60};   //   (try A0/20/E0 if flipped)
            6'd8 : rom = {T_CMD, 8'h21};   // inversion on (8'h20 if colors wrong)
            6'd9 : rom = {T_CMD, 8'h13};
            6'd10: rom = {T_CMD, 8'h29};   // display on
            6'd11: rom = {T_DLY, 8'd100};
            6'd12: rom = {T_END, 8'h00};
            6'd16: rom = {T_CMD, 8'h2A};   // full-screen window
            6'd17: rom = {T_DAT, 8'h00};
            6'd18: rom = {T_DAT, 8'h00};
            6'd19: rom = {T_DAT, 8'h01};
            6'd20: rom = {T_DAT, 8'h3F};
            6'd21: rom = {T_CMD, 8'h2B};
            6'd22: rom = {T_DAT, 8'h00};
            6'd23: rom = {T_DAT, 8'h00};
            6'd24: rom = {T_DAT, 8'h00};
            6'd25: rom = {T_DAT, 8'hEF};
            6'd26: rom = {T_CMD, 8'h2C};
            default: rom = {T_END, 8'h00};
        endcase
    endfunction

    function signed [9:0] sinq;
        input [6:0] a;
        case (a)
            7'd0:sinq=10'sd0; 7'd1:sinq=10'sd4; 7'd2:sinq=10'sd9; 7'd3:sinq=10'sd13; 7'd4:sinq=10'sd18; 7'd5:sinq=10'sd22;
            7'd6:sinq=10'sd27; 7'd7:sinq=10'sd31; 7'd8:sinq=10'sd36; 7'd9:sinq=10'sd40; 7'd10:sinq=10'sd44; 7'd11:sinq=10'sd49;
            7'd12:sinq=10'sd53; 7'd13:sinq=10'sd58; 7'd14:sinq=10'sd62; 7'd15:sinq=10'sd66; 7'd16:sinq=10'sd71; 7'd17:sinq=10'sd75;
            7'd18:sinq=10'sd79; 7'd19:sinq=10'sd83; 7'd20:sinq=10'sd88; 7'd21:sinq=10'sd92; 7'd22:sinq=10'sd96; 7'd23:sinq=10'sd100;
            7'd24:sinq=10'sd104; 7'd25:sinq=10'sd108; 7'd26:sinq=10'sd112; 7'd27:sinq=10'sd116; 7'd28:sinq=10'sd120; 7'd29:sinq=10'sd124;
            7'd30:sinq=10'sd128; 7'd31:sinq=10'sd132; 7'd32:sinq=10'sd136; 7'd33:sinq=10'sd139; 7'd34:sinq=10'sd143; 7'd35:sinq=10'sd147;
            7'd36:sinq=10'sd150; 7'd37:sinq=10'sd154; 7'd38:sinq=10'sd158; 7'd39:sinq=10'sd161; 7'd40:sinq=10'sd165; 7'd41:sinq=10'sd168;
            7'd42:sinq=10'sd171; 7'd43:sinq=10'sd175; 7'd44:sinq=10'sd178; 7'd45:sinq=10'sd181; 7'd46:sinq=10'sd184; 7'd47:sinq=10'sd187;
            7'd48:sinq=10'sd190; 7'd49:sinq=10'sd193; 7'd50:sinq=10'sd196; 7'd51:sinq=10'sd199; 7'd52:sinq=10'sd202; 7'd53:sinq=10'sd204;
            7'd54:sinq=10'sd207; 7'd55:sinq=10'sd210; 7'd56:sinq=10'sd212; 7'd57:sinq=10'sd215; 7'd58:sinq=10'sd217; 7'd59:sinq=10'sd219;
            7'd60:sinq=10'sd222; 7'd61:sinq=10'sd224; 7'd62:sinq=10'sd226; 7'd63:sinq=10'sd228; 7'd64:sinq=10'sd230; 7'd65:sinq=10'sd232;
            7'd66:sinq=10'sd234; 7'd67:sinq=10'sd236; 7'd68:sinq=10'sd237; 7'd69:sinq=10'sd239; 7'd70:sinq=10'sd241; 7'd71:sinq=10'sd242;
            7'd72:sinq=10'sd243; 7'd73:sinq=10'sd245; 7'd74:sinq=10'sd246; 7'd75:sinq=10'sd247; 7'd76:sinq=10'sd248; 7'd77:sinq=10'sd249;
            7'd78:sinq=10'sd250; 7'd79:sinq=10'sd251; 7'd80:sinq=10'sd252; 7'd81:sinq=10'sd253; 7'd82:sinq=10'sd254; 7'd83:sinq=10'sd254;
            7'd84:sinq=10'sd255; 7'd85:sinq=10'sd255; 7'd86:sinq=10'sd255; 7'd87:sinq=10'sd256; 7'd88:sinq=10'sd256; 7'd89:sinq=10'sd256;
            7'd90:sinq=10'sd256;
            default: sinq = 10'sd0;
        endcase
    endfunction

    function signed [9:0] sin_deg;
        input [7:0] a;
        sin_deg = (a <= 8'd90) ? sinq(a[6:0]) : sinq(8'd180 - a);
    endfunction

    function signed [9:0] cos_deg;
        input [7:0] a;
        cos_deg = (a <= 8'd90) ? sinq(8'd90 - a) : -sinq(a - 8'd90);
    endfunction

    function on_ray;
        input signed [10:0] fx, fy;
        input signed [9:0]  c, s;
        reg signed [21:0] cr, dt;
        begin
            cr = fx * s - fy * c;
            dt = fx * c + fy * s;
            on_ray = (dt >= 0) && (cr <= 22'sd200) && (cr >= -22'sd200);
        end
    endfunction

    // binary (0..999) -> 3 BCD digits
    function [11:0] bin2bcd;
        input [9:0] b;
        integer i;
        reg [21:0] s;
        begin
            s = {12'd0, b};
            for (i = 0; i < 10; i = i + 1) begin
                if (s[13:10] >= 4'd5) s[13:10] = s[13:10] + 4'd3;
                if (s[17:14] >= 4'd5) s[17:14] = s[17:14] + 4'd3;
                if (s[21:18] >= 4'd5) s[21:18] = s[21:18] + 4'd3;
                s = s << 1;
            end
            bin2bcd = s[21:10];
        end
    endfunction

    reg  [8:0] px = 9'd0;
    reg  [7:0] py = 8'd0;

    // 5x7 font: returns one row (5 bits, bit 4 = left)
    function [4:0] font_row;
        input [4:0] ch;
        input [2:0] row;
        case ({ch, row})
            {5'd0, 3'd0}: font_row = 5'h0E;
            {5'd0, 3'd1}: font_row = 5'h11;
            {5'd0, 3'd2}: font_row = 5'h13;
            {5'd0, 3'd3}: font_row = 5'h15;
            {5'd0, 3'd4}: font_row = 5'h19;
            {5'd0, 3'd5}: font_row = 5'h11;
            {5'd0, 3'd6}: font_row = 5'h0E;
            {5'd1, 3'd0}: font_row = 5'h04;
            {5'd1, 3'd1}: font_row = 5'h0C;
            {5'd1, 3'd2}: font_row = 5'h04;
            {5'd1, 3'd3}: font_row = 5'h04;
            {5'd1, 3'd4}: font_row = 5'h04;
            {5'd1, 3'd5}: font_row = 5'h04;
            {5'd1, 3'd6}: font_row = 5'h0E;
            {5'd2, 3'd0}: font_row = 5'h0E;
            {5'd2, 3'd1}: font_row = 5'h11;
            {5'd2, 3'd2}: font_row = 5'h01;
            {5'd2, 3'd3}: font_row = 5'h02;
            {5'd2, 3'd4}: font_row = 5'h04;
            {5'd2, 3'd5}: font_row = 5'h08;
            {5'd2, 3'd6}: font_row = 5'h1F;
            {5'd3, 3'd0}: font_row = 5'h1F;
            {5'd3, 3'd1}: font_row = 5'h02;
            {5'd3, 3'd2}: font_row = 5'h04;
            {5'd3, 3'd3}: font_row = 5'h02;
            {5'd3, 3'd4}: font_row = 5'h01;
            {5'd3, 3'd5}: font_row = 5'h11;
            {5'd3, 3'd6}: font_row = 5'h0E;
            {5'd4, 3'd0}: font_row = 5'h02;
            {5'd4, 3'd1}: font_row = 5'h06;
            {5'd4, 3'd2}: font_row = 5'h0A;
            {5'd4, 3'd3}: font_row = 5'h12;
            {5'd4, 3'd4}: font_row = 5'h1F;
            {5'd4, 3'd5}: font_row = 5'h02;
            {5'd4, 3'd6}: font_row = 5'h02;
            {5'd5, 3'd0}: font_row = 5'h1F;
            {5'd5, 3'd1}: font_row = 5'h10;
            {5'd5, 3'd2}: font_row = 5'h1E;
            {5'd5, 3'd3}: font_row = 5'h01;
            {5'd5, 3'd4}: font_row = 5'h01;
            {5'd5, 3'd5}: font_row = 5'h11;
            {5'd5, 3'd6}: font_row = 5'h0E;
            {5'd6, 3'd0}: font_row = 5'h06;
            {5'd6, 3'd1}: font_row = 5'h08;
            {5'd6, 3'd2}: font_row = 5'h10;
            {5'd6, 3'd3}: font_row = 5'h1E;
            {5'd6, 3'd4}: font_row = 5'h11;
            {5'd6, 3'd5}: font_row = 5'h11;
            {5'd6, 3'd6}: font_row = 5'h0E;
            {5'd7, 3'd0}: font_row = 5'h1F;
            {5'd7, 3'd1}: font_row = 5'h01;
            {5'd7, 3'd2}: font_row = 5'h02;
            {5'd7, 3'd3}: font_row = 5'h04;
            {5'd7, 3'd4}: font_row = 5'h08;
            {5'd7, 3'd5}: font_row = 5'h08;
            {5'd7, 3'd6}: font_row = 5'h08;
            {5'd8, 3'd0}: font_row = 5'h0E;
            {5'd8, 3'd1}: font_row = 5'h11;
            {5'd8, 3'd2}: font_row = 5'h11;
            {5'd8, 3'd3}: font_row = 5'h0E;
            {5'd8, 3'd4}: font_row = 5'h11;
            {5'd8, 3'd5}: font_row = 5'h11;
            {5'd8, 3'd6}: font_row = 5'h0E;
            {5'd9, 3'd0}: font_row = 5'h0E;
            {5'd9, 3'd1}: font_row = 5'h11;
            {5'd9, 3'd2}: font_row = 5'h11;
            {5'd9, 3'd3}: font_row = 5'h0F;
            {5'd9, 3'd4}: font_row = 5'h01;
            {5'd9, 3'd5}: font_row = 5'h02;
            {5'd9, 3'd6}: font_row = 5'h0C;
            {5'd11, 3'd0}: font_row = 5'h0E;
            {5'd11, 3'd1}: font_row = 5'h11;
            {5'd11, 3'd2}: font_row = 5'h11;
            {5'd11, 3'd3}: font_row = 5'h1F;
            {5'd11, 3'd4}: font_row = 5'h11;
            {5'd11, 3'd5}: font_row = 5'h11;
            {5'd11, 3'd6}: font_row = 5'h11;
            {5'd12, 3'd0}: font_row = 5'h0E;
            {5'd12, 3'd1}: font_row = 5'h11;
            {5'd12, 3'd2}: font_row = 5'h10;
            {5'd12, 3'd3}: font_row = 5'h10;
            {5'd12, 3'd4}: font_row = 5'h10;
            {5'd12, 3'd5}: font_row = 5'h11;
            {5'd12, 3'd6}: font_row = 5'h0E;
            {5'd13, 3'd0}: font_row = 5'h1C;
            {5'd13, 3'd1}: font_row = 5'h12;
            {5'd13, 3'd2}: font_row = 5'h11;
            {5'd13, 3'd3}: font_row = 5'h11;
            {5'd13, 3'd4}: font_row = 5'h11;
            {5'd13, 3'd5}: font_row = 5'h12;
            {5'd13, 3'd6}: font_row = 5'h1C;
            {5'd14, 3'd0}: font_row = 5'h1F;
            {5'd14, 3'd1}: font_row = 5'h10;
            {5'd14, 3'd2}: font_row = 5'h10;
            {5'd14, 3'd3}: font_row = 5'h1E;
            {5'd14, 3'd4}: font_row = 5'h10;
            {5'd14, 3'd5}: font_row = 5'h10;
            {5'd14, 3'd6}: font_row = 5'h1F;
            {5'd15, 3'd0}: font_row = 5'h0E;
            {5'd15, 3'd1}: font_row = 5'h11;
            {5'd15, 3'd2}: font_row = 5'h10;
            {5'd15, 3'd3}: font_row = 5'h17;
            {5'd15, 3'd4}: font_row = 5'h11;
            {5'd15, 3'd5}: font_row = 5'h11;
            {5'd15, 3'd6}: font_row = 5'h0F;
            {5'd16, 3'd0}: font_row = 5'h0E;
            {5'd16, 3'd1}: font_row = 5'h04;
            {5'd16, 3'd2}: font_row = 5'h04;
            {5'd16, 3'd3}: font_row = 5'h04;
            {5'd16, 3'd4}: font_row = 5'h04;
            {5'd16, 3'd5}: font_row = 5'h04;
            {5'd16, 3'd6}: font_row = 5'h0E;
            {5'd17, 3'd0}: font_row = 5'h11;
            {5'd17, 3'd1}: font_row = 5'h12;
            {5'd17, 3'd2}: font_row = 5'h14;
            {5'd17, 3'd3}: font_row = 5'h18;
            {5'd17, 3'd4}: font_row = 5'h14;
            {5'd17, 3'd5}: font_row = 5'h12;
            {5'd17, 3'd6}: font_row = 5'h11;
            {5'd18, 3'd0}: font_row = 5'h10;
            {5'd18, 3'd1}: font_row = 5'h10;
            {5'd18, 3'd2}: font_row = 5'h10;
            {5'd18, 3'd3}: font_row = 5'h10;
            {5'd18, 3'd4}: font_row = 5'h10;
            {5'd18, 3'd5}: font_row = 5'h10;
            {5'd18, 3'd6}: font_row = 5'h1F;
            {5'd19, 3'd0}: font_row = 5'h11;
            {5'd19, 3'd1}: font_row = 5'h1B;
            {5'd19, 3'd2}: font_row = 5'h15;
            {5'd19, 3'd3}: font_row = 5'h15;
            {5'd19, 3'd4}: font_row = 5'h11;
            {5'd19, 3'd5}: font_row = 5'h11;
            {5'd19, 3'd6}: font_row = 5'h11;
            {5'd20, 3'd0}: font_row = 5'h11;
            {5'd20, 3'd1}: font_row = 5'h11;
            {5'd20, 3'd2}: font_row = 5'h19;
            {5'd20, 3'd3}: font_row = 5'h15;
            {5'd20, 3'd4}: font_row = 5'h13;
            {5'd20, 3'd5}: font_row = 5'h11;
            {5'd20, 3'd6}: font_row = 5'h11;
            {5'd21, 3'd0}: font_row = 5'h0E;
            {5'd21, 3'd1}: font_row = 5'h11;
            {5'd21, 3'd2}: font_row = 5'h11;
            {5'd21, 3'd3}: font_row = 5'h11;
            {5'd21, 3'd4}: font_row = 5'h11;
            {5'd21, 3'd5}: font_row = 5'h11;
            {5'd21, 3'd6}: font_row = 5'h0E;
            {5'd22, 3'd0}: font_row = 5'h1E;
            {5'd22, 3'd1}: font_row = 5'h11;
            {5'd22, 3'd2}: font_row = 5'h11;
            {5'd22, 3'd3}: font_row = 5'h1E;
            {5'd22, 3'd4}: font_row = 5'h14;
            {5'd22, 3'd5}: font_row = 5'h12;
            {5'd22, 3'd6}: font_row = 5'h11;
            {5'd23, 3'd0}: font_row = 5'h0F;
            {5'd23, 3'd1}: font_row = 5'h10;
            {5'd23, 3'd2}: font_row = 5'h10;
            {5'd23, 3'd3}: font_row = 5'h0E;
            {5'd23, 3'd4}: font_row = 5'h01;
            {5'd23, 3'd5}: font_row = 5'h01;
            {5'd23, 3'd6}: font_row = 5'h1E;
            {5'd24, 3'd0}: font_row = 5'h1F;
            {5'd24, 3'd1}: font_row = 5'h04;
            {5'd24, 3'd2}: font_row = 5'h04;
            {5'd24, 3'd3}: font_row = 5'h04;
            {5'd24, 3'd4}: font_row = 5'h04;
            {5'd24, 3'd5}: font_row = 5'h04;
            {5'd24, 3'd6}: font_row = 5'h04;
            {5'd25, 3'd0}: font_row = 5'h11;
            {5'd25, 3'd1}: font_row = 5'h11;
            {5'd25, 3'd2}: font_row = 5'h11;
            {5'd25, 3'd3}: font_row = 5'h11;
            {5'd25, 3'd4}: font_row = 5'h11;
            {5'd25, 3'd5}: font_row = 5'h11;
            {5'd25, 3'd6}: font_row = 5'h0E;
            {5'd26, 3'd3}: font_row = 5'h1F;
            {5'd27, 3'd0}: font_row = 5'h0C;
            {5'd27, 3'd1}: font_row = 5'h12;
            {5'd27, 3'd2}: font_row = 5'h12;
            {5'd27, 3'd3}: font_row = 5'h0C;
            {5'd28, 3'd0}: font_row = 5'h1E;
            {5'd28, 3'd1}: font_row = 5'h11;
            {5'd28, 3'd2}: font_row = 5'h11;
            {5'd28, 3'd3}: font_row = 5'h1E;
            {5'd28, 3'd4}: font_row = 5'h11;
            {5'd28, 3'd5}: font_row = 5'h11;
            {5'd28, 3'd6}: font_row = 5'h1E;
            {5'd29, 3'd0}: font_row = 5'h07;
            {5'd29, 3'd1}: font_row = 5'h02;
            {5'd29, 3'd2}: font_row = 5'h02;
            {5'd29, 3'd3}: font_row = 5'h02;
            {5'd29, 3'd4}: font_row = 5'h02;
            {5'd29, 3'd5}: font_row = 5'h12;
            {5'd29, 3'd6}: font_row = 5'h0C;
            {5'd30, 3'd0}: font_row = 5'h1F;
            {5'd30, 3'd1}: font_row = 5'h10;
            {5'd30, 3'd2}: font_row = 5'h10;
            {5'd30, 3'd3}: font_row = 5'h1E;
            {5'd30, 3'd4}: font_row = 5'h10;
            {5'd30, 3'd5}: font_row = 5'h10;
            {5'd30, 3'd6}: font_row = 5'h10;
            {5'd31, 3'd0}: font_row = 5'h11;
            {5'd31, 3'd1}: font_row = 5'h11;
            {5'd31, 3'd2}: font_row = 5'h11;
            {5'd31, 3'd3}: font_row = 5'h11;
            {5'd31, 3'd4}: font_row = 5'h11;
            {5'd31, 3'd5}: font_row = 5'h0A;
            {5'd31, 3'd6}: font_row = 5'h04;
            default: font_row = 5'h00;
        endcase
    endfunction

    wire [5:0] q6 = px / 9'd6;          // 6-px character cells
    wire [2:0] r6 = px % 9'd6;
    wire [4:0] q12 = q6[5:1];           // 12-px cells (scale 2)
    wire [3:0] r12 = q6[0] ? ({1'b0, r6} + 4'd6) : {1'b0, r6};
    reg        st_hit;
    reg [4:0]  st_ch;
    reg [2:0]  st_col, st_row;
    reg [15:0] st_fg;
    always @(*) begin
        st_hit = 1'b0; st_ch = 5'd10; st_col = 3'd7; st_row = 3'd0; st_fg = C_BLACK;
        if (py >= 8'd3 && py < 8'd17 && q12 >= 5 && q12 < 21) begin   // "ULTRASONIC RADAR"
            st_hit = 1'b1; st_fg = C_TXT;
            st_col = r12[3:1]; st_row = (py - 8'd3) >> 1;
            case (q12 - 5)
                0: st_ch = 5'd25;   // U
                1: st_ch = 5'd18;   // L
                2: st_ch = 5'd24;   // T
                3: st_ch = 5'd22;   // R
                4: st_ch = 5'd11;   // A
                5: st_ch = 5'd23;   // S
                6: st_ch = 5'd21;   // O
                7: st_ch = 5'd20;   // N
                8: st_ch = 5'd16;   // I
                9: st_ch = 5'd12;   // C
                10: st_ch = 5'd10;   //  
                11: st_ch = 5'd22;   // R
                12: st_ch = 5'd11;   // A
                13: st_ch = 5'd13;   // D
                14: st_ch = 5'd11;   // A
                15: st_ch = 5'd22;   // R
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd20 && py < 8'd27 && q6 >= 3 && q6 < 8) begin   // "ANGLE"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd20;
            case (q6 - 3)
                0: st_ch = 5'd11;   // A
                1: st_ch = 5'd20;   // N
                2: st_ch = 5'd15;   // G
                3: st_ch = 5'd18;   // L
                4: st_ch = 5'd14;   // E
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd20 && py < 8'd27 && q6 >= 20 && q6 < 24) begin   // "DIST"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd20;
            case (q6 - 20)
                0: st_ch = 5'd13;   // D
                1: st_ch = 5'd16;   // I
                2: st_ch = 5'd23;   // S
                3: st_ch = 5'd24;   // T
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd20 && py < 8'd27 && q6 >= 38 && q6 < 42) begin   // "MODE"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd20;
            case (q6 - 38)
                0: st_ch = 5'd19;   // M
                1: st_ch = 5'd21;   // O
                2: st_ch = 5'd13;   // D
                3: st_ch = 5'd14;   // E
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd28 && py < 8'd42 && q12 >= 4 && q12 < 5) begin   // "^"
            st_hit = 1'b1; st_fg = C_TXT;
            st_col = r12[3:1]; st_row = (py - 8'd28) >> 1;
            case (q12 - 4)
                0: st_ch = 5'd27;   // ^
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd35 && py < 8'd42 && q6 >= 27 && q6 < 29) begin   // "CM"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd35;
            case (q6 - 27)
                0: st_ch = 5'd12;   // C
                1: st_ch = 5'd19;   // M
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd44 && py < 8'd51 && q6 >= 2 && q6 < 5) begin   // "OBJ"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd44;
            case (q6 - 2)
                0: st_ch = 5'd21;   // O
                1: st_ch = 5'd28;   // B
                2: st_ch = 5'd29;   // J
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd44 && py < 8'd51 && q6 >= 12 && q6 < 16) begin   // "NEAR"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd44;
            case (q6 - 12)
                0: st_ch = 5'd20;   // N
                1: st_ch = 5'd14;   // E
                2: st_ch = 5'd11;   // A
                3: st_ch = 5'd22;   // R
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd44 && py < 8'd51 && q6 >= 21 && q6 < 26) begin   // "CM AT"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd44;
            case (q6 - 21)
                0: st_ch = 5'd12;   // C
                1: st_ch = 5'd19;   // M
                2: st_ch = 5'd10;   //  
                3: st_ch = 5'd11;   // A
                4: st_ch = 5'd24;   // T
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd44 && py < 8'd51 && q6 >= 38 && q6 < 44) begin   // "MOTION"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd44;
            case (q6 - 38)
                0: st_ch = 5'd19;   // M
                1: st_ch = 5'd21;   // O
                2: st_ch = 5'd24;   // T
                3: st_ch = 5'd16;   // I
                4: st_ch = 5'd21;   // O
                5: st_ch = 5'd20;   // N
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 32 && q6 < 34) begin   // "10"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 32)
                0: st_ch = 5'd1;   // 1
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 38 && q6 < 40) begin   // "20"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 38)
                0: st_ch = 5'd2;   // 2
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 45 && q6 < 47) begin   // "30"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 45)
                0: st_ch = 5'd3;   // 3
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 51 && q6 < 53) begin   // "40"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 51)
                0: st_ch = 5'd4;   // 4
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 19 && q6 < 21) begin   // "10"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 19)
                0: st_ch = 5'd1;   // 1
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 13 && q6 < 15) begin   // "20"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 13)
                0: st_ch = 5'd2;   // 2
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 7 && q6 < 9) begin   // "30"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 7)
                0: st_ch = 5'd3;   // 3
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd229 && py < 8'd236 && q6 >= 1 && q6 < 3) begin   // "40"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd229;
            case (q6 - 1)
                0: st_ch = 5'd4;   // 4
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd141 && py < 8'd148 && q6 >= 49 && q6 < 51) begin   // "30"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd141;
            case (q6 - 49)
                0: st_ch = 5'd3;   // 3
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd82 && py < 8'd89 && q6 >= 39 && q6 < 41) begin   // "60"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd82;
            case (q6 - 39)
                0: st_ch = 5'd6;   // 6
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd62 && py < 8'd69 && q6 >= 26 && q6 < 28) begin   // "90"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd62;
            case (q6 - 26)
                0: st_ch = 5'd9;   // 9
                1: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd82 && py < 8'd89 && q6 >= 12 && q6 < 15) begin   // "120"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd82;
            case (q6 - 12)
                0: st_ch = 5'd1;   // 1
                1: st_ch = 5'd2;   // 2
                2: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
        else if (py >= 8'd141 && py < 8'd148 && q6 >= 2 && q6 < 5) begin   // "150"
            st_hit = 1'b1; st_fg = C_LABEL;
            st_col = r6; st_row = py - 8'd141;
            case (q6 - 2)
                0: st_ch = 5'd1;   // 1
                1: st_ch = 5'd5;   // 5
                2: st_ch = 5'd0;   // 0
                default: st_ch = 5'd10;
            endcase
        end
    end
    wire [4:0] st_bits = font_row(st_ch, st_row);
    wire       st_on   = st_hit && (st_col < 3'd5) && st_bits[3'd4 - st_col];

    wire signed [10:0] gx = $signed({2'b00, px}) - 11'sd160;
    wire signed [10:0] gy = 11'sd225 - $signed({3'b000, py});
    wire signed [22:0] g2 = gx * gx + gy * gy;

    wire g_in    = (gy >= 0) && (g2 <= 23'sd22801);
    wire g_outer = (gy >= 0) && (g2 >= 23'sd22201 && g2 <= 23'sd22801); // r = 150
    wire g_ring  = (g2 >= 23'sd1369  && g2 <= 23'sd1521 ) ||  // r = 38  (10 cm)
                   (g2 >= 23'sd5625  && g2 <= 23'sd5929 ) ||  // r = 76  (20 cm)
                   (g2 >= 23'sd12769 && g2 <= 23'sd13225);    // r = 114 (30 cm)
    wire g_base  = (gy == 0) && (gx >= -11'sd150) && (gx <= 11'sd150);
    wire g_spk   = on_ray(gx, gy,  10'sd222, 10'sd128) ||
                   on_ray(gx, gy,  10'sd128, 10'sd222) ||
                   on_ray(gx, gy,  10'sd0,   10'sd256) ||
                   on_ray(gx, gy, -10'sd128, 10'sd222) ||
                   on_ray(gx, gy, -10'sd222, 10'sd128);
    wire g_sep   = (py == 8'd52);                             // panel divider

    wire [15:0] bg_color = st_on               ? st_fg     :
                           g_sep               ? C_GRID    :
                           (g_outer || g_base) ? C_GRID_HI :
                           (g_in && (g_ring || g_spk)) ? C_GRID : C_BLACK;

    reg  [7:0]        ra = 8'd0;
    reg  signed [9:0] rc = 10'sd0, rs = 10'sd0;
    reg  [8:0]        rp = 9'd0;          // object radius in pixels
    reg               rhit = 1'b0, rbri = 1'b0, rmov = 1'b0;
    reg  [7:0]        rr = 8'd0;          // current radius 0..150

    wire signed [19:0] mx = $signed({1'b0, rr}) * rc;
    wire signed [19:0] my = $signed({1'b0, rr}) * rs;
    wire signed [10:0] cxw = 11'sd160 + (mx >>> 8);
    wire signed [10:0] cyw = 11'sd225 - (my >>> 8);

    wire [8:0] rr9      = {1'b0, rr};
    wire on_outer = (rr == 8'd150);
    wire on_ring  = (rr == 8'd38) || (rr == 8'd76) || (rr == 8'd114);
    wire on_spoke = (ra == 8'd30) || (ra == 8'd60) || (ra == 8'd90) ||
                    (ra == 8'd120) || (ra == 8'd150);
    wire at_obj   = rhit && (rr9 + 9'd2 >= rp) && (rr9 <= rp + 9'd2);
    wire beyond   = rhit && (rr9 > rp + 9'd2);

    wire [15:0] line_color = at_obj   ? (rmov ? (rbri ? C_MOVE : C_MOVE_F)
                                                  : (rbri ? C_BLIP : C_BLIP_F)) :
                             on_outer ? C_GRID_HI :
                             on_ring  ? C_GRID    :
                             beyond   ? (rbri ? C_OBJ  : C_OBJ_F)  :
                             rbri     ? C_SWEEP   :
                             on_spoke ? C_GRID    : C_TRAIL;

    reg  [7:0]  n_ang  = 8'd0;
    reg  [9:0]  n_cm   = 10'd0;
    reg         n_ok   = 1'b0, n_hit = 1'b0;
    reg  [1:0]  n_mode = 2'd0;
    reg  [6:0]  n_objs = 7'd0;
    reg  [9:0]  n_near = 10'd0;
    reg  [7:0]  n_nang = 8'd0;
    reg         n_nok  = 1'b0, n_motion = 1'b0;
    reg  [2:0]  win    = 3'd0;
    reg  [5:0]  wx     = 6'd0;            // column inside the window
    reg  [3:0]  wy     = 4'd0;            // row inside the window

    wire [11:0] bcd_a = bin2bcd({2'b00, n_ang});
    wire [11:0] bcd_d = bin2bcd(n_cm);
    wire [11:0] bcd_o = bin2bcd({3'b000, n_objs});
    wire [11:0] bcd_n = bin2bcd(n_near);
    wire [11:0] bcd_g = bin2bcd({2'b00, n_nang});

    wire       w_big = (win <= 3'd2);     // 2x characters
    wire [2:0] wq2   = (wx >= 6'd48) ? 3'd4 : (wx >= 6'd36) ? 3'd3 :
                       (wx >= 6'd24) ? 3'd2 : (wx >= 6'd12) ? 3'd1 : 3'd0;
    wire [2:0] wq1   = (wx >= 6'd12) ? 3'd2 : (wx >= 6'd6) ? 3'd1 : 3'd0;
    wire [2:0] wq    = w_big ? wq2 : wq1;                 // character number
    wire [5:0] wr    = w_big ? (wx - wq2 * 6'd12) : (wx - wq1 * 6'd6);
    wire [2:0] wcol  = w_big ? wr[3:1] : wr[2:0];         // column in the 5x7 glyph
    wire [2:0] wrow  = w_big ? wy[3:1] : wy[2:0];         // row in the 5x7 glyph

    function [4:0] dig;                   // digit q of a 3-digit BCD number
        input [11:0] b;
        input [2:0]  q;
        case (q)
            3'd0:    dig = {1'b0, b[11:8]};
            3'd1:    dig = {1'b0, b[7:4]};
            3'd2:    dig = {1'b0, b[3:0]};
            default: dig = 5'd10;
        endcase
    endfunction

    function [4:0] pick5;                 // character q of a 5-char string
        input [24:0] str;                 // {c0, c1, c2, c3, c4}
        input [2:0]  q;
        case (q)
            3'd0:    pick5 = str[24:20];
            3'd1:    pick5 = str[19:15];
            3'd2:    pick5 = str[14:10];
            3'd3:    pick5 = str[9:5];
            default: pick5 = str[4:0];
        endcase
    endfunction

    // character codes: 0-9 digits, 10 space, 11 A, 12 C, 13 D, 14 E, 15 G,
    // 16 I, 17 K, 18 L, 19 M, 20 N, 21 O, 22 R, 23 S, 24 T, 25 U, 26 -,
    // 27 degree, 28 B, 29 J, 30 F, 31 V
    localparam [24:0] S_SCAN  = {5'd23, 5'd12, 5'd11, 5'd20, 5'd10};
    localparam [24:0] S_ALERT = {5'd11, 5'd18, 5'd14, 5'd22, 5'd24};
    localparam [24:0] S_LOCK  = {5'd18, 5'd21, 5'd12, 5'd17, 5'd10};
    localparam [24:0] S_MOVE  = {5'd19, 5'd21, 5'd31, 5'd14, 5'd10};

    reg [4:0]  w_ch;
    reg [15:0] w_fg;
    always @(*) begin
        w_ch = 5'd10;
        w_fg = C_TXT;
        case (win)
            3'd0: w_ch = dig(bcd_a, wq);                               // angle
            3'd1: begin                                                // distance
                w_fg = n_hit ? C_RED : C_TXT;
                w_ch = n_ok ? dig(bcd_d, wq) : 5'd26;
            end
            3'd2: case (n_mode)                                        // mode
                2'd1:    begin w_ch = pick5(S_ALERT, wq); w_fg = C_RED; end
                2'd2:    begin w_ch = pick5(S_LOCK,  wq); w_fg = C_YEL; end
                2'd3:    begin w_ch = pick5(S_MOVE,  wq); w_fg = C_ORG; end
                default: begin w_ch = pick5(S_SCAN,  wq); w_fg = C_TXT; end
            endcase
            3'd3: w_ch = (wq == 3'd0) ? {1'b0, bcd_o[7:4]}             // objects
                                      : {1'b0, bcd_o[3:0]};
            3'd4: begin                                                // nearest cm
                w_fg = n_nok ? C_RED : C_TXT;
                w_ch = n_nok ? dig(bcd_n, wq) : 5'd26;
            end
            3'd5: w_ch = n_nok ? dig(bcd_g, wq) : 5'd26;               // its angle
            default: begin                                             // motion
                w_fg = n_motion ? C_YEL : C_TXT;
                w_ch = n_motion ? ((wq == 3'd0) ? 5'd21 : (wq == 3'd1) ? 5'd20 : 5'd10)
                                : ((wq == 3'd0) ? 5'd21 : 5'd30);      // ON / OFF
            end
        endcase
    end
    wire [4:0]  w_bits  = font_row(w_ch, wrow);
    wire        w_on    = (wcol < 3'd5) && w_bits[3'd4 - wcol];
    wire [15:0] w_color = w_on ? w_fg : C_BLACK;
    wire [5:0]  w_last  = (win <= 3'd1) ? 6'd35 : (win == 3'd2) ? 6'd59 :
                          (win == 3'd3) ? 6'd11 : 6'd17;
    wire [3:0]  h_last  = w_big ? 4'd13 : 4'd6;

    reg  [8:0]  bx0 = 0, bx1 = 0;
    reg  [7:0]  by0 = 0, by1 = 0;
    reg  [15:0] bcol = 16'd0;
    reg  [4:0]  bidx = 5'd0;

    reg  [8:0]  blk_byte;                 // {dc, data}
    always @(*) begin
        case (bidx)
            5'd0 : blk_byte = {1'b0, 8'h2A};
            5'd1 : blk_byte = {1'b1, 7'd0, bx0[8]};
            5'd2 : blk_byte = {1'b1, bx0[7:0]};
            5'd3 : blk_byte = {1'b1, 7'd0, bx1[8]};
            5'd4 : blk_byte = {1'b1, bx1[7:0]};
            5'd5 : blk_byte = {1'b0, 8'h2B};
            5'd6 : blk_byte = {1'b1, 8'h00};
            5'd7 : blk_byte = {1'b1, by0};
            5'd8 : blk_byte = {1'b1, 8'h00};
            5'd9 : blk_byte = {1'b1, by1};
            5'd10: blk_byte = {1'b0, 8'h2C};
            default: blk_byte = bidx[0] ? {1'b1, bcol[15:8]} : {1'b1, bcol[7:0]};
        endcase
    end

    localparam L_RST_LO = 5'd0,  L_RST_HI = 5'd1,  L_ROM    = 5'd2,
               L_DELAY  = 5'd3,  L_SEND   = 5'd4,  L_WAIT1  = 5'd5,
               L_WAIT   = 5'd6,  L_PIX_HI = 5'd7,  L_PIX_LO = 5'd8,
               L_IDLE   = 5'd9,  L_RAY    = 5'd10, L_BLKW   = 5'd11,
               L_BLK    = 5'd12, L_BSEND  = 5'd13, L_NEXT   = 5'd14,
               L_WIN    = 5'd15, L_WHDR   = 5'd16, L_WPIX_HI= 5'd17,
               L_WPIX_LO= 5'd18, L_WNEXT  = 5'd19;

    reg [4:0]  st   = L_RST_LO;
    reg [4:0]  ret  = L_ROM;
    reg [5:0]  idx  = 6'd0;
    reg [23:0] dcnt = 24'd0;
    reg [15:0] color = 16'd0;
    wire [9:0] r = rom(idx);

    assign ready = (st == L_IDLE);

    always @(posedge clk) begin
        spi_start <= 1'b0;
        if (rst) begin
            st <= L_RST_LO; dcnt <= 0; lcd_res <= 1'b0;
        end else case (st)
            // ---- reset + init ----
            L_RST_LO: begin
                lcd_res <= 1'b0;
                if (dcnt == 24'd500_000) begin dcnt <= 0; st <= L_RST_HI; end
                else dcnt <= dcnt + 1'b1;
            end
            L_RST_HI: begin
                lcd_res <= 1'b1;
                if (dcnt == 24'd6_000_000) begin dcnt <= 0; idx <= 0; st <= L_ROM; end
                else dcnt <= dcnt + 1'b1;
            end
            L_ROM: case (r[9:8])
                T_CMD, T_DAT: begin
                    spi_dc <= (r[9:8] == T_DAT); spi_data <= r[7:0];
                    idx <= idx + 1'b1; ret <= L_ROM; st <= L_SEND;
                end
                T_DLY: begin
                    dcnt <= r[7:0] * 24'd50_000; idx <= idx + 1'b1; st <= L_DELAY;
                end
                default: begin
                    if (idx < 6'd16) idx <= 6'd16;                   // -> background
                    else begin px <= 0; py <= 0; st <= L_PIX_HI; end
                end
            endcase
            L_DELAY: if (dcnt == 0) st <= L_ROM; else dcnt <= dcnt - 1'b1;

            L_SEND:  begin spi_start <= 1'b1; st <= L_WAIT1; end
            L_WAIT1: st <= L_WAIT;
            L_WAIT:  if (!spi_busy) st <= ret;

            L_PIX_HI: begin
                color <= bg_color;
                spi_dc <= 1'b1; spi_data <= bg_color[15:8];
                ret <= L_PIX_LO; st <= L_SEND;
            end
            L_PIX_LO: begin
                spi_dc <= 1'b1; spi_data <= color[7:0]; st <= L_SEND;
                if (px == 9'd319) begin
                    px <= 0;
                    if (py == 8'd239) begin py <= 0; ret <= L_IDLE; end
                    else begin py <= py + 1'b1; ret <= L_PIX_HI; end
                end else begin
                    px <= px + 1'b1; ret <= L_PIX_HI;
                end
            end

            L_IDLE: begin
                if (draw_req) begin
                    ra   <= d_ang;
                    rhit <= d_hit;
                    rbri <= d_bright;
                    rmov <= d_move;
                    rp   <= (d_cm * 14'd15) >> 2;     // 40 cm = 150 px
                    st   <= L_RAY;
                end else if (info_req) begin
                    n_ang <= i_ang; n_cm <= i_cm; n_ok <= i_ok;
                    n_hit <= i_hit; n_mode <= i_mode;
                    n_objs <= i_objs; n_near <= i_near; n_nang <= i_nang;
                    n_nok  <= i_nok;  n_motion <= i_motion;
                    win   <= 3'd0;
                    st    <= L_WIN;
                end
            end

            L_RAY: begin
                rc <= cos_deg(ra); rs <= sin_deg(ra); rr <= 8'd0;
                st <= L_BLKW;
            end
            L_BLKW: st <= L_BLK;
            L_BLK: begin
                bx0  <= cxw[8:0] - 9'd1;  bx1 <= cxw[8:0] + 9'd1;
                by0  <= cyw[7:0] - 8'd1;  by1 <= cyw[7:0] + 8'd1;
                bcol <= line_color;
                bidx <= 5'd0;
                st   <= L_BSEND;
            end
            L_BSEND: begin
                spi_dc   <= blk_byte[8];
                spi_data <= blk_byte[7:0];
                bidx     <= bidx + 1'b1;
                ret      <= (bidx == 5'd28) ? L_NEXT : L_BSEND;
                st       <= L_SEND;
            end
            L_NEXT: begin
                if (rr >= 8'd150) st <= L_IDLE;
                else begin rr <= rr + 8'd2; st <= L_BLKW; end
            end

            L_WIN: begin
                case (win)
                    3'd0: begin bx0 <= 9'd12;  bx1 <= 9'd47;  by0 <= 8'd28; by1 <= 8'd41; end
                    3'd1: begin bx0 <= 9'd120; bx1 <= 9'd155; by0 <= 8'd28; by1 <= 8'd41; end
                    3'd2: begin bx0 <= 9'd228; bx1 <= 9'd287; by0 <= 8'd28; by1 <= 8'd41; end
                    3'd3: begin bx0 <= 9'd36;  bx1 <= 9'd47;  by0 <= 8'd44; by1 <= 8'd50; end
                    3'd4: begin bx0 <= 9'd102; bx1 <= 9'd119; by0 <= 8'd44; by1 <= 8'd50; end
                    3'd5: begin bx0 <= 9'd162; bx1 <= 9'd179; by0 <= 8'd44; by1 <= 8'd50; end
                    default: begin bx0 <= 9'd270; bx1 <= 9'd287; by0 <= 8'd44; by1 <= 8'd50; end
                endcase
                wx   <= 6'd0;  wy  <= 4'd0;
                bidx <= 5'd0;
                st   <= L_WHDR;
            end
            L_WHDR: begin
                spi_dc   <= blk_byte[8];
                spi_data <= blk_byte[7:0];
                bidx     <= bidx + 1'b1;
                ret      <= (bidx == 5'd10) ? L_WPIX_HI : L_WHDR;
                st       <= L_SEND;
            end
            L_WPIX_HI: begin
                color  <= w_color;
                spi_dc <= 1'b1; spi_data <= w_color[15:8];
                ret <= L_WPIX_LO; st <= L_SEND;
            end
            L_WPIX_LO: begin
                spi_dc <= 1'b1; spi_data <= color[7:0]; st <= L_SEND;
                if (wx == w_last) begin
                    wx <= 6'd0;
                    if (wy == h_last) ret <= L_WNEXT;
                    else begin wy <= wy + 1'b1; ret <= L_WPIX_HI; end
                end else begin
                    wx <= wx + 1'b1; ret <= L_WPIX_HI;
                end
            end
            L_WNEXT: begin
                if (win == 3'd6) st <= L_IDLE;
                else begin win <= win + 1'b1; st <= L_WIN; end
            end

            default: st <= L_RST_LO;
        endcase
    end
endmodule