// src/amba/apb_i2c_wrapper.v
// AMBA APB Wrapper Shell for the I2C Master Controller
module apb_i2c_wrapper #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    // --- AMBA APB Bus Interface ---
    input  wire                  PCLK,
    input  wire                  PRESETn,
    input  wire [ADDR_WIDTH-1:0] PADDR,
    input  wire                  PSEL,
    input  wire                  PENABLE,
    input  wire                  PWRITE,
    input  wire [DATA_WIDTH-1:0] PWDATA,
    output reg  [DATA_WIDTH-1:0] PRDATA,
    output wire                  PREADY,

    // --- Physical Hardware I/O Pins ---
    output wire                  scl,
    inout  wire                  sda
);

    // Instant access bus interface handshake
    assign PREADY = 1'b1;

    // --- Internal Software Accessible Registers ---
    reg        reg_read_write;
    reg [6:0]  reg_addr;
    reg [7:0]  reg_tx_data;
    reg        i2c_start_strobe;

    // --- Core Read-Only Monitoring Wires ---
    wire [7:0] core_rx_data;
    wire       core_busy;
    wire       core_done;
    wire       core_ack_error;

    // --- APB Register Write Logic ---
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            reg_read_write   <= 1'b0;
            reg_addr         <= 7'd0;
            reg_tx_data      <= 8'd0;
            i2c_start_strobe <= 1'b0;
        end else begin
            i2c_start_strobe <= 1'b0; // Auto-clearing single cycle strobe

            if (PSEL && PENABLE && PWRITE) begin
                case (PADDR[3:0])
                    4'h0: begin
                        reg_read_write   <= PWDATA[1];
                        i2c_start_strobe <= PWDATA[0]; // Self-clears next cycle
                    end
                    4'h4: reg_addr    <= PWDATA[6:0];
                    4'h8: reg_tx_data <= PWDATA[7:0];
                    // 4'hC is read-only Receive Data register
                    default: ;
                endcase
            end
        end
    end

    // --- APB Register Read-Back Logic ---
    always @(*) begin
        PRDATA = 32'd0;
        if (PSEL && !PWRITE) begin
            case (PADDR[3:0])
                4'h0:    PRDATA = {27'd0, core_ack_error, core_done, core_busy, reg_read_write, 1'b0};
                4'h4:    PRDATA = {25'd0, reg_addr};
                4'h8:    PRDATA = {24'd0, reg_tx_data};
                4'hC:    PRDATA = {24'd0, core_rx_data};
                default: PRDATA = 32'd0;
            endcase
        end
    end

    // --- Instantiate Core I2C Engine Hardware ---
    i2c_master #(
        .CLK_FREQ(50_000_000),
        .I2C_FREQ(100_000)
    ) u_i2c_core (
        .clk       (PCLK),
        .rst_n     (PRESETn),
        .start     (i2c_start_strobe),
        .read_write(reg_read_write),
        .addr      (reg_addr),
        .tx_data   (reg_tx_data),
        .rx_data   (core_rx_data),
        .busy      (core_busy),
        .done      (core_done),
        .ack_error (core_ack_error),
        .scl       (scl),
        .sda       (sda)
    );

endmodule
