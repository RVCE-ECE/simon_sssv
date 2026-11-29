
`default_nettype none

module tt_um_simon32_crypto (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

    wire [3:0] addr     = uio_in[3:0];
    wire       we       = uio_in[4];
    wire       start_in = uio_in[5];

    // z0 sequence, first 32 elements (element i is bit i). The paper's full
    // 62-bit sequence is not needed: only rounds 0..31 are executed.
    localparam [31:0] Z32 = 32'hB386_A45F;

    // ---------------- state ----------------
    reg [15:0] L, R;                 // cipher state  (pt[31:16]=L, pt[15:0]=R)
    reg [15:0] k0, k1, k2, k3;       // key words     (k0 = key[15:0] = round key)
    reg [4:0]  cnt;                  // round counter (also indexes Z32)
    reg        busy, done, start_d;

    wire start_rise = start_in & ~start_d;
    wire go         = start_rise & ~busy;

    // ---------------- round logic ----------------
    // f(x) = ((x<<<1) & (x<<<8)) ^ (x<<<2)
    wire [15:0] f_out = ({L[14:0], L[15]} & {L[7:0], L[15:8]}) ^ {L[13:0], L[15:14]};

    // key schedule: k_new = C ^ z ^ k0 ^ (I ^ ror1)(ror3(k3) ^ k1)
    wire [15:0] tmp_a  = {k3[2:0], k3[15:3]} ^ k1;
    wire [15:0] tmp_b  = tmp_a ^ {tmp_a[0], tmp_a[15:1]};
    wire [15:0] new_k3 = 16'hFFFC ^ {15'd0, Z32[cnt]} ^ k0 ^ tmp_b;

    // ---------------- datapath + byte writes (no reset) ----------------
    always @(posedge clk) begin
        if (busy) begin
            L  <= R ^ f_out ^ k0;    // k0 is the current round key
            R  <= L;
            k0 <= k1;
            k1 <= k2;
            k2 <= k3;
            k3 <= new_k3;
        end else if (we) begin
            case (addr)
                4'd0:  R[7:0]   <= ui_in;
                4'd1:  R[15:8]  <= ui_in;
                4'd2:  L[7:0]   <= ui_in;
                4'd3:  L[15:8]  <= ui_in;
                4'd4:  k0[7:0]  <= ui_in;
                4'd5:  k0[15:8] <= ui_in;
                4'd6:  k1[7:0]  <= ui_in;
                4'd7:  k1[15:8] <= ui_in;
                4'd8:  k2[7:0]  <= ui_in;
                4'd9:  k2[15:8] <= ui_in;
                4'd10: k3[7:0]  <= ui_in;
                4'd11: k3[15:8] <= ui_in;
                default: ;
            endcase
        end
    end

    // ---------------- control ----------------
    always @(posedge clk) begin
        if (!rst_n) begin
            start_d <= 1'b0;
            busy    <= 1'b0;
            done    <= 1'b0;
            cnt     <= 5'd0;
        end else begin
            start_d <= start_in;
            if (go) begin
                busy <= 1'b1;
                done <= 1'b0;
                cnt  <= 5'd0;
            end else if (busy) begin
                cnt <= cnt + 5'd1;
                if (cnt == 5'd31) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end
            end
        end
    end

    // ---------------- readback ----------------
    reg [7:0] rdata;
    always @(*) begin
        case (addr)
            4'd0:  rdata = R[7:0];
            4'd1:  rdata = R[15:8];
            4'd2:  rdata = L[7:0];
            4'd3:  rdata = L[15:8];
            4'd12: rdata = {6'b0, done, busy};
            default: rdata = 8'h00;
        endcase
    end

    assign uo_out  = rdata;
    assign uio_out = {done, 7'b0};
    assign uio_oe  = 8'b1000_0000;   // only uio[7] is an output

    wire _unused_ok = &{ena, uio_in[7:6], 1'b0};

endmodule