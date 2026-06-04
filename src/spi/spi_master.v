// spi_master.v — Automotive ECU SPI Master
// Supports all 4 CPOL/CPHA modes via parameters
// Two CS outputs: cs_eeprom (fault log) and cs_display (instrument cluster)
module spi_master #(
    parameter CLK_FREQ   = 50_000_000,
    parameter SPI_FREQ   = 1_000_000,
    parameter CPOL       = 0,
    parameter CPHA       = 0,
    parameter DATA_WIDTH = 8
)(
    input  wire                  clk,
    input  wire                  rst_n,
    input  wire                  start,
    input  wire [DATA_WIDTH-1:0] tx_data,
    input  wire                  cs_sel,
    output reg  [DATA_WIDTH-1:0] rx_data,
    output reg                   done,
    output reg                   busy,
    output reg                   sclk,
    output reg                   mosi,
    input  wire                  miso,
    output reg                   cs_eeprom,
    output reg                   cs_display
);

localparam CLK_DIV = CLK_FREQ / (SPI_FREQ * 2);

localparam IDLE     = 2'd0;
localparam TRANSFER = 2'd1;
localparam FINISH   = 2'd2;

reg [7:0]              clk_cnt;
reg [3:0]              bit_cnt;
reg [DATA_WIDTH-1:0]   shift_reg;
reg                    clk_edge;
reg [1:0]              state;

wire sclk_idle = CPOL ? 1'b1 : 1'b0;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state      <= IDLE;
        sclk       <= sclk_idle;
        mosi       <= 0;
        cs_eeprom  <= 1;
        cs_display <= 1;
        rx_data    <= 0;
        done       <= 0;
        busy       <= 0;
        clk_cnt    <= 0;
        bit_cnt    <= 0;
        shift_reg  <= 0;
        clk_edge   <= 0;
    end else begin
        done <= 0;

        case (state)
            IDLE: begin
                sclk <= sclk_idle;
                busy <= 0;
                if (start) begin
                    shift_reg  <= tx_data;
                    bit_cnt    <= DATA_WIDTH - 1;
                    clk_cnt    <= 0;
                    clk_edge   <= 0;
                    busy       <= 1;
                    cs_eeprom  <= cs_sel ? 1'b1 : 1'b0;
                    cs_display <= cs_sel ? 1'b0 : 1'b1;
                    if (!CPHA) mosi <= tx_data[DATA_WIDTH-1];
                    state <= TRANSFER;
                end
            end

            TRANSFER: begin
                if (clk_cnt >= CLK_DIV - 1) begin
                    clk_cnt  <= 0;
                    clk_edge <= ~clk_edge;
                    sclk     <= clk_edge ^ CPOL;

                    if (clk_edge == CPHA) begin
                        rx_data <= {rx_data[DATA_WIDTH-2:0], miso};
                    end else begin
                        if (bit_cnt > 0) begin
                            bit_cnt <= bit_cnt - 1;
                            mosi    <= shift_reg[bit_cnt - 1];
                        end else begin
                            state <= FINISH;
                        end
                    end
                end else begin
                    clk_cnt <= clk_cnt + 1;
                end
            end

            FINISH: begin
                sclk       <= sclk_idle;
                cs_eeprom  <= 1;
                cs_display <= 1;
                done       <= 1;
                busy       <= 0;
                state      <= IDLE;
            end

            default: state <= IDLE;
        endcase
    end
end

endmodule
