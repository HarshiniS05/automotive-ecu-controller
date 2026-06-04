// src/amba/apb_uart_wrapper.v
// AMBA APB Wrapper Shell for the Automotive OBD-II Diagnostics Core
module apb_uart_wrapper #(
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
    input  wire                  uart_rx,
    output wire                  uart_tx
);

    // Instant zero wait-state execution handshake
    assign PREADY = 1'b1;

    // --- Internal Software Configuration Registers ---
    reg [7:0]  reg_engine_temp;
    reg [15:0] reg_rpm;
    reg [7:0]  reg_dtc_code_0;
    reg [7:0]  reg_dtc_code_1;
    reg        reg_dtc_valid;
    reg        reg_crash_event;
    reg [7:0]  reg_crash_speed;
    reg [7:0]  reg_crash_temp;
    reg [15:0] reg_crash_rpm;

    // Latch loopback for event flags generated out of the core
    wire       core_clear_dtc;
    reg        clear_dtc_latch;

    // --- APB Register Write Logic ---
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            reg_engine_temp <= 8'd0;
            reg_rpm         <= 16'd0;
            reg_dtc_code_0  <= 8'd0;
            reg_dtc_code_1  <= 8'd0;
            reg_dtc_valid   <= 1'b0;
            reg_crash_event <= 1'b0;
            reg_crash_speed <= 8'd0;
            reg_crash_temp  <= 8'd0;
            reg_crash_rpm   <= 16'd0;
        end else if (PSEL && PENABLE && PWRITE) begin
            case (PADDR[7:0])
                8'h00: reg_engine_temp <= PWDATA[7:0];
                8'h04: reg_rpm         <= PWDATA[15:0];
                8'h08: begin
                    reg_dtc_code_0  <= PWDATA[7:0];
                    reg_dtc_code_1  <= PWDATA[15:8];
                    reg_dtc_valid   <= PWDATA[16];
                end
                8'h0C: reg_crash_event <= PWDATA[0];
                8'h10: begin
                    reg_crash_speed <= PWDATA[7:0];
                    reg_crash_temp  <= PWDATA[15:8];
                end
                8'h14: reg_crash_rpm   <= PWDATA[15:0];
                default: ;
            endcase
        end
    end

    // --- APB Register Read-Back Logic ---
    always @(*) begin
        PRDATA = 32'd0;
        if (PSEL && !PWRITE) begin
            case (PADDR[7:0])
                8'h00: PRDATA = {24'd0, reg_engine_temp};
                8'h04: PRDATA = {16'd0, reg_rpm};
                8'h08: PRDATA = {15'd0, reg_dtc_valid, reg_dtc_code_1, reg_dtc_code_0};
                8'h0C: PRDATA = {23'd0, clear_dtc_latch, 7'd0, reg_crash_event};
                8'h10: PRDATA = {16'd0, reg_crash_temp, reg_crash_speed};
                8'h14: PRDATA = {16'd0, reg_crash_rpm};
                default: PRDATA = 32'd0;
            endcase
        end
    end

    // --- Interrupt/Event Latch Processing Logic ---
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            clear_dtc_latch <= 1'b0;
        end else begin
            if (core_clear_dtc)
                clear_dtc_latch <= 1'b1;
            else if (PSEL && PENABLE && !PWRITE && (PADDR[7:0] == 8'h0C))
                clear_dtc_latch <= 1'b0; // Auto-clear status field on reading
        end
    end

    // --- Instantiate Real Automotive Core IP ---
    uart_obd u_uart_core (
        .clk        (PCLK),
        .rst_n      (PRESETn),
        .rx         (uart_rx),
        .tx         (uart_tx),
        .engine_temp(reg_engine_temp),
        .rpm        (reg_rpm),
        .dtc_code_0 (reg_dtc_code_0),
        .dtc_code_1 (reg_dtc_code_1),
        .dtc_valid  (reg_dtc_valid),
        .clear_dtc  (core_clear_dtc),
        .crash_event(reg_crash_event),
        .crash_speed(reg_crash_speed),
        .crash_temp (reg_crash_temp),
        .crash_rpm  (reg_crash_rpm)
    );

endmodule
