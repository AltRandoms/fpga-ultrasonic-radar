module radar2 (
    input  wire       CLOCK_50,
    input  wire [0:0] KEY,
    input  wire [2:0] SW,         // SW[0] lock, SW[1] mute, SW[2] motion mode
    // ultrasonic + servo
    input  wire       ECHO,
    output wire       TRIG,
    output wire       SERVO,
    output wire       BUZZER,
    // LCD
    output wire       LCD_SCL,
    output wire       LCD_SDA,
    output wire       LCD_RES,
    output wire       LCD_DC,
    output wire       LCD_CS,
    output wire       LCD_BLK,
    // board display
    output wire [6:0] HEX0, HEX1, HEX2,      // distance (cm)
    output wire [6:0] HEX4, HEX5, HEX6,      // angle (deg)
    output wire [1:0] LEDG,
    output wire [1:0] LEDR        // LEDR[0] = locked, LEDR[1] = muted
);
    localparam MIN_ANG   = 8'd15;          // sweep limits (degrees)
    localparam MAX_ANG   = 8'd165;
    localparam MAX_CM    = 10'd40;         // radar range
    localparam MOTION_CM = 10'd10;         // change that counts as moving (cm)
    localparam HOLD      = 27'd75_000_000; // keep ALERT/MOVE on screen 1.5 s
    localparam LOCK_WIN  = 10'd20;         // locked object may move +/- cm
    localparam MIRROR    = 1'b0;           // 1 = flip screen direction
    localparam SETTLE    = 23'd2_000_000;  // 40 ms per 1-degree step (MG996R)
    localparam PING_GAP  = 21'd1_000_000;  // 20 ms between repeated pings
    localparam NONE      = 10'd999;        // "no echo"

    reg k1 = 1'b1, k2 = 1'b1;
    always @(posedge CLOCK_50) begin k1 <= KEY[0]; k2 <= k1; end
    wire rst = ~k2;

    reg [2:0] sw1 = 3'd0, sw2 = 3'd0;
    always @(posedge CLOCK_50) begin sw1 <= SW; sw2 <= sw1; end
    wire lock_en   = sw2[0];
    wire mute      = sw2[1];
    wire motion_md = sw2[2];

    reg [7:0] ang = 8'd15;
    servo_pwm #(.MIN_W(30_000), .DEG_W(500)) u_servo (
        .clk(CLOCK_50), .angle(ang), .pwm(SERVO)
    );

    reg        us_start = 1'b0;
    wire       us_done, us_valid;
    wire [9:0] us_cm;
    ultrasonic u_us (
        .clk(CLOCK_50), .rst(rst), .start(us_start), .echo(ECHO),
        .trig(TRIG), .done(us_done), .cm(us_cm), .valid(us_valid)
    );
    wire [9:0] us_val = (us_valid && us_cm != 0) ? us_cm : NONE;

    reg [9:0]  cur_cm   = 10'd0;
    reg        cur_ok   = 1'b0;      // got an echo
    reg        cur_in   = 1'b0;      // object within MAX_CM
    reg        cur_mov  = 1'b0;      // object is moving
    reg        alert    = 1'b0;      // counts as a detection right now
    reg        locked   = 1'b0;

    reg [6:0]  objs     = 7'd0;      // objects in the last full sweep
    reg [9:0]  near_cm  = 10'd0;
    reg [7:0]  near_ang = 8'd0;
    reg        near_ok  = 1'b0;
    reg [6:0]  run_objs = 7'd0;      // counting during this sweep
    reg [9:0]  run_near = NONE;
    reg [7:0]  run_nang = 8'd0;
    reg        prev_al  = 1'b0;

    reg [26:0] hold     = 27'd0;
    reg        hold_mov = 1'b0;      // last detection was a moving object
    reg [9:0]  hold_cm  = 10'd0;     // its distance (buzzer speed)
    wire       recent   = (hold != 27'd0);
    wire [1:0] cur_mode = locked ? 2'd2 :
                          recent ? (hold_mov ? 2'd3 : 2'd1) : 2'd0;

    reg        draw_req = 1'b0;
    reg  [7:0] d_ang    = 8'd0;
    reg  [9:0] d_cm     = 10'd0;
    reg        d_hit    = 1'b0;
    reg        d_bright = 1'b0;
    reg        d_move   = 1'b0;
    reg        info_req = 1'b0;
    wire       lcd_ready;

    lcd_radar #(.HALF(25), .CPOL(0)) u_lcd (
        .clk(CLOCK_50), .rst(rst),
        .draw_req(draw_req), .d_ang(d_ang), .d_cm(d_cm),
        .d_hit(d_hit), .d_bright(d_bright), .d_move(d_move),
        .info_req(info_req), .i_ang(ang), .i_cm(cur_cm), .i_ok(cur_ok),
        .i_hit(alert), .i_mode(cur_mode),
        .i_objs(objs), .i_near(near_cm), .i_nang(near_ang), .i_nok(near_ok),
        .i_motion(motion_md),
        .ready(lcd_ready),
        .lcd_scl(LCD_SCL), .lcd_sda(LCD_SDA), .lcd_res(LCD_RES),
        .lcd_dc(LCD_DC), .lcd_cs(LCD_CS)
    );
    assign LCD_BLK = 1'b1;

    function [7:0] scr;                         // angle on the screen
        input [7:0] a;
        scr = MIRROR ? (8'd180 - a) : a;
    endfunction

    reg [9:0] base [0:180];
    reg       bval [0:180];
    wire [9:0] b_cm = base[ang];
    wire       b_ok = bval[ang];
    wire [9:0] b_lo = base[ang - 1'b1];
    wire       v_lo = bval[ang - 1'b1];
    wire [9:0] b_hi = base[ang + 1'b1];
    wire       v_hi = bval[ang + 1'b1];

    reg [1:0]  mcount = 2'd0;
    reg [9:0]  m0 = NONE, m1 = NONE, m2 = NONE;
    reg        triple = 1'b0;        // this position uses 3 pings
    reg [20:0] gap    = 21'd0;

    function [9:0] median3;
        input [9:0] a, b, c;
        begin
            if      ((a <= b && b <= c) || (c <= b && b <= a)) median3 = b;
            else if ((b <= a && a <= c) || (c <= a && a <= b)) median3 = a;
            else                                               median3 = c;
        end
    endfunction
    wire [9:0] med = triple ? median3(m0, m1, m2) : m0;

    // moving = in range, room already learned here, and distance changed
    wire med_in  = (med != NONE) && (med <= MAX_CM);
    function differs;                            // |a - b| > MOTION_CM
        input [9:0] a, b;
        differs = (a > b + MOTION_CM) || (b > a + MOTION_CM);
    endfunction
    // moving = different from what was seen at this angle AND its neighbours
    wire med_mov = med_in && b_ok && differs(med, b_cm) &&
                   (!v_lo || differs(med, b_lo)) &&
                   (!v_hi || differs(med, b_hi));
    wire med_alr = med_in && (!motion_md || med_mov);


    localparam C_INIT = 4'd0,  C_MOVE = 4'd1,  C_DIM  = 4'd2,  C_DIMW = 4'd3,
               C_INFO = 4'd4,  C_INFW = 4'd5,  C_SETL = 4'd6,  C_TRIG = 4'd7,
               C_MEAS = 4'd8,  C_GAP  = 4'd9,  C_MED  = 4'd10, C_BRT  = 4'd11,
               C_BRTW = 4'd12, C_DEC  = 4'd13;

    reg [3:0]  cst       = C_INIT;
    reg        dir_up    = 1'b1;
    reg [22:0] settle    = 23'd0;
    reg        have_last = 1'b0;
    reg [7:0]  last_ang  = 8'd0;
    reg [9:0]  last_cm   = 10'd0;
    reg        last_hit  = 1'b0, last_mov = 1'b0;
    reg        miss1     = 1'b0;
    reg [9:0]  lock_cm   = 10'd0;
    reg [1:0]  info_cnt  = 2'd0;
    reg [1:0]  last_mode = 2'd3;
    reg        last_mot  = 1'b0;
    wire       info_due  = (info_cnt == 2'd0) || (cur_mode != last_mode) ||
                           (motion_md != last_mot);

    // locked object still there?
    wire still = cur_in && (cur_cm + LOCK_WIN >= lock_cm) && (cur_cm <= lock_cm + LOCK_WIN);
    // object drawn on the radar: any object, or only moving ones in motion mode
    wire show_obj = motion_md ? cur_mov : cur_in;

    // sweep about to turn around (end of a full sweep)
    wire sweep_end = dir_up ? (ang >= MAX_ANG) : (ang <= MIN_ANG);

    integer i;
    always @(posedge CLOCK_50) begin
        draw_req <= 1'b0;
        info_req <= 1'b0;
        us_start <= 1'b0;
        if (settle != 23'h7F_FFFF) settle <= settle + 1'b1;
        if (hold != 27'd0) hold <= hold - 1'b1;

        if (rst) begin
            cst <= C_INIT; ang <= MIN_ANG; dir_up <= 1'b1;
            locked <= 1'b0; have_last <= 1'b0; mcount <= 2'd0;
            last_mode <= 2'd3; info_cnt <= 2'd0;
            objs <= 7'd0; near_ok <= 1'b0;
            run_objs <= 7'd0; run_near <= NONE; prev_al <= 1'b0;
            for (i = 0; i <= 180; i = i + 1) bval[i] <= 1'b0;   // forget the room
        end else case (cst)
            C_INIT: if (lcd_ready) cst <= C_MOVE;

            C_MOVE: begin settle <= 23'd0; cst <= C_DIM; end

            C_DIM: begin
                if (have_last && !locked) begin
                    if (lcd_ready) begin
                        d_ang <= scr(last_ang); d_cm <= last_cm; d_hit <= last_hit;
                        d_move <= last_mov; d_bright <= 1'b0; draw_req <= 1'b1;
                        cst <= C_DIMW;
                    end
                end else cst <= C_INFO;
            end
            C_DIMW: cst <= C_INFO;

            C_INFO: begin
                if (!info_due) cst <= C_SETL;
                else if (lcd_ready) begin
                    info_req  <= 1'b1;
                    last_mode <= cur_mode;
                    last_mot  <= motion_md;
                    cst       <= C_INFW;
                end
            end
            C_INFW: cst <= C_SETL;

            C_SETL: if (settle >= SETTLE && lcd_ready) begin
                triple <= locked;            // locked: always 3 pings
                mcount <= 2'd0;
                cst    <= C_TRIG;
            end

            C_TRIG: begin us_start <= 1'b1; cst <= C_MEAS; end
            C_MEAS: if (us_done) begin
                case (mcount)
                    2'd0:    m0 <= us_val;
                    2'd1:    m1 <= us_val;
                    default: m2 <= us_val;
                endcase
                if ((mcount == 2'd0 && (locked || us_val <= MAX_CM + 10'd10)) ||
                     mcount == 2'd1) begin
                    triple <= 1'b1;          // in range: confirm with 2 more
                    mcount <= mcount + 1'b1;
                    gap    <= 21'd0;
                    cst    <= C_GAP;
                end else
                    cst    <= C_MED;
            end
            C_GAP: if (gap >= PING_GAP) cst <= C_TRIG; else gap <= gap + 1'b1;

            C_MED: begin
                cur_ok  <= (med != NONE);
                cur_cm  <= (med == NONE) ? 10'd0 : med;
                cur_in  <= med_in;
                cur_mov <= med_mov;
                alert   <= locked ? med_in : med_alr;
                if (locked ? med_in : med_alr) begin
                    hold     <= HOLD;
                    hold_mov <= motion_md;
                    hold_cm  <= med;
                end
                if (!locked) begin
                    // remember the room at this angle
                    base[ang] <= med;
                    bval[ang] <= 1'b1;
                    // statistics for this sweep
                    if (med_alr && !prev_al) run_objs <= run_objs + 1'b1;
                    if (med_alr && med < run_near) begin
                        run_near <= med; run_nang <= ang;
                    end
                    prev_al <= med_alr;
                end
                cst <= locked ? C_DEC : C_BRT;
            end

            C_BRT: begin
                d_ang <= scr(ang); d_cm <= cur_cm; d_hit <= show_obj;
                d_move <= cur_mov; d_bright <= 1'b1; draw_req <= 1'b1;
                last_ang <= ang; last_cm <= cur_cm; last_hit <= show_obj;
                last_mov <= cur_mov; have_last <= 1'b1;
                cst <= C_BRTW;
            end
            C_BRTW: cst <= C_DEC;

            C_DEC: begin
                info_cnt <= info_cnt + 1'b1;
                cst      <= C_MOVE;

                if (!locked && lock_en && alert) begin
                    locked  <= 1'b1;
                    lock_cm <= cur_cm;
                    miss1   <= 1'b0;
                end
                else if (locked) begin
                    if (!lock_en) locked <= 1'b0;
                    else if (still) begin
                        lock_cm <= cur_cm; miss1 <= 1'b0;
                    end else if (!miss1)
                        miss1 <= 1'b1;               // one miss may be noise
                    else begin
                        locked  <= 1'b0;             // gone: carry on sweeping
                        prev_al <= 1'b0;
                    end
                end
                else begin
                    if (sweep_end) begin
                        objs     <= run_objs;
                        near_ok  <= (run_near != NONE);
                        near_cm  <= run_near;
                        near_ang <= run_nang;
                        run_objs <= 7'd0; run_near <= NONE; prev_al <= 1'b0;
                        dir_up   <= ~dir_up;
                        ang      <= dir_up ? ang - 1'b1 : ang + 1'b1;
                    end else
                        ang <= dir_up ? ang + 1'b1 : ang - 1'b1;
                end
            end
            default: cst <= C_INIT;
        endcase
    end

    wire [11:0] bcd_cm  = bin2bcd(cur_cm);
    wire [11:0] bcd_ang = bin2bcd({2'b00, ang});
    localparam [6:0] DASH = 7'b0111111;

    assign HEX0 = cur_ok ? seg7(bcd_cm[3:0])  : DASH;
    assign HEX1 = cur_ok ? seg7(bcd_cm[7:4])  : DASH;
    assign HEX2 = cur_ok ? seg7(bcd_cm[11:8]) : DASH;
    assign HEX4 = seg7(bcd_ang[3:0]);
    assign HEX5 = seg7(bcd_ang[7:4]);
    assign HEX6 = seg7(bcd_ang[11:8]);

    assign LEDG[0] = ECHO;
    assign LEDG[1] = recent;
    assign LEDR[0] = locked;
    assign LEDR[1] = mute;

    buzzer #(.ACTIVE(1), .INVERT(1)) u_buz (
        .clk(CLOCK_50), .on((recent || locked) && !mute),
        .cm(locked ? cur_cm : hold_cm), .out(BUZZER)
    );

    function [11:0] bin2bcd;                    // 0..999 -> 3 BCD digits
        input [9:0] b;
        integer k;
        reg [21:0] s;
        begin
            s = {12'd0, b};
            for (k = 0; k < 10; k = k + 1) begin
                if (s[13:10] >= 4'd5) s[13:10] = s[13:10] + 4'd3;
                if (s[17:14] >= 4'd5) s[17:14] = s[17:14] + 4'd3;
                if (s[21:18] >= 4'd5) s[21:18] = s[21:18] + 4'd3;
                s = s << 1;
            end
            bin2bcd = s[21:10];
        end
    endfunction

    function [6:0] seg7;                        // active-LOW segments
        input [3:0] d;
        case (d)
            4'd0: seg7 = 7'b1000000;  4'd1: seg7 = 7'b1111001;
            4'd2: seg7 = 7'b0100100;  4'd3: seg7 = 7'b0110000;
            4'd4: seg7 = 7'b0011001;  4'd5: seg7 = 7'b0010010;
            4'd6: seg7 = 7'b0000010;  4'd7: seg7 = 7'b1111000;
            4'd8: seg7 = 7'b0000000;  4'd9: seg7 = 7'b0010000;
            default: seg7 = 7'b1111111;
        endcase
    endfunction
endmodule