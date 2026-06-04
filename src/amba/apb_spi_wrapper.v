// src/amba/apb_spi_wrapper.v
// AMBA APB Wrapper Shell for the Dual-CS SPI Master Core
module apb_spi_wrapper #(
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
    output wire                  spi_sclk,
    output wire                  spi_mosi,
    input  wire                  spi_miso,
    output wire                  spi_cs_eeprom,
    output wire                  spi_cs_display
);

    // Instant execution handshake
    assign PREADY = 1'b1;

    // Internal Configuration Registers
    reg [7:0] reg_tx_data;
    reg       reg_cs_sel;       // 0 = EEPROM, 1 = Instrument Display
    reg       spi_start_strobe;

    // Core Monitoring Wires
    wire [7:0] core_rx_data;
    wire       core_busy;
    wire       core_done;

    // --- APB Register Write Logic ---
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            reg_tx_data      <= 8'd0;
            reg_cs_sel       <= 1'b0;
            spi_start_strobe <= 1'b0;
        end else begin
            spi_start_strobe <= 1'b0; // Auto-clearing strobe

            if (PSEL && PENABLE && PWRITE) begin
                case (PADDR[3:0])
                    4'h0: begin
                        spi_start_strobe <= PWDATA[0]; // Bit 0 drives execution
                        reg_cs_sel       <= PWDATA[1]; // Bit 1 selects targeted slave layout
                    end
                    4'h4: reg_tx_data    <= PWDATA[7:0];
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
                4'h0:    PRDATA = {30'd0, reg_cs_sel, 1'b0};
                4'h4:    PRDATA = {24'd0, reg_tx_data};
                4'h8:    PRDATA = {24'd0, core_rx_data};
                4'hC:    PRDATA = {30'd0, core_done, core_busy};
                default: PRDATA = 32'd0;
            endcase
        end
    end

    // --- Instantiate Your Core SPI Master Hardware ---
    spi_master u_spi_core (
        .clk        (PCLK),
        .rst_n      (PRESETn),
        .start      (spi_start_strobe),
        .tx_data    (reg_tx_data),
        .cs_sel     (reg_cs_sel),
        .rx_data    (core_rx_data),
        .done       (core_done),
        .busy       (core_busy),
        .sclk       (spi_sclk),
        .mosi       (spi_mosi),
        .miso       (spi_miso),
        .cs_eeprom  (spi_cs_eeprom),
        .cs_display (spi_cs_display)
    );

endmodule
