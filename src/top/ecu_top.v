// src/top/ecu_top.v
// Top-Level Automotive ECU SoC Integration
module ecu_top #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    // --- Global Clock & Reset ---
    input  wire                    aclk,
    input  wire                    aresetn,

    // --- High-Speed AXI4-Lite Slave Interface ---
    input  wire [ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  wire                    s_axi_awvalid,
    output wire                    s_axi_awready,
    
    input  wire [DATA_WIDTH-1:0]   s_axi_wdata,
    input  wire                    s_axi_wvalid,
    output wire                    s_axi_wready,
    
    output wire [1:0]              s_axi_bresp,
    output wire                    s_axi_bvalid,
    input  wire                    s_axi_bready,

    input  wire [ADDR_WIDTH-1:0]   s_axi_araddr,
    input  wire                    s_axi_arvalid,
    output wire                    s_axi_arready,
    
    output wire [DATA_WIDTH-1:0]   s_axi_rdata,
    output wire [1:0]              s_axi_rresp,
    output wire                    s_axi_rvalid,
    input  wire                    s_axi_rready,

    // --- Physical Microcontroller External I/O Pins ---
    input  wire                    uart_rx,
    output wire                    uart_tx,
    
    output wire                    spi_sclk,
    output wire                    spi_mosi,
    input  wire                    spi_miso,
    output wire                    spi_cs_eeprom,
    output wire                    spi_cs_display,
    
    output wire                    scl,
    inout  wire                    sda,
    
    output wire                    pwm_fan_out
);

    // --- Interconnect Bus Routing Wires (Bridge to Peripherals) ---
    wire [ADDR_WIDTH-1:0] bridge_paddr;
    wire                  bridge_pwrite;
    wire                  bridge_psel;
    wire                  bridge_penable;
    wire [DATA_WIDTH-1:0] bridge_pwdata;
    
    // --- Peripheral Return Mux Wires (Peripherals to Bridge) ---
    reg  [DATA_WIDTH-1:0] multiplexed_prdata;
    wire                  multiplexed_pready;

    // --- Individual Peripheral Selection Controls ---
    reg psel_uart;
    reg psel_spi;
    reg psel_i2c;
    reg psel_pwm;

    // --- Individual Peripheral Data Return Buses ---
    wire [DATA_WIDTH-1:0] prdata_uart;
    wire [DATA_WIDTH-1:0] prdata_spi;
    wire [DATA_WIDTH-1:0] prdata_i2c;
    wire [DATA_WIDTH-1:0] prdata_pwm;

    wire pready_uart;
    wire pready_spi;
    wire pready_i2c;
    wire pready_pwm;

    // =========================================================================
    // 🌉 AXI4-LITE TO AMBA APB INTERCONNECT BRIDGE INSTANTIATION
    // =========================================================================
    axi2apb_bridge #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_axi_bridge (
        .aclk         (aclk),
        .aresetn      (aresetn),
        .s_axi_awaddr (s_axi_awaddr),
        .s_axi_awvalid(s_axi_awvalid),
        .s_axi_awready(s_axi_awready),
        .s_axi_wdata  (s_axi_wdata),
        .s_axi_wvalid (s_axi_wvalid),
        .s_axi_wready (s_axi_wready),
        .s_axi_bresp  (s_axi_bresp),
        .s_axi_bvalid (s_axi_bvalid),
        .s_axi_bready (s_axi_bready),
        .s_axi_araddr (s_axi_araddr),
        .s_axi_arvalid(s_axi_arvalid),
        .s_axi_arready(s_axi_arready),
        .s_axi_rdata  (s_axi_rdata),
        .s_axi_rresp  (s_axi_rresp),
        .s_axi_rvalid (s_axi_rvalid),
        .s_axi_rready (s_axi_rready),
        .paddr        (bridge_paddr),
        .pwrite       (bridge_pwrite),
        .psel         (bridge_psel),
        .penable      (bridge_penable),
        .pwdata       (bridge_pwdata),
        .prdata       (multiplexed_prdata),
        .pready       (multiplexed_pready)
    );

    // =========================================================================
    // 🗺️ COMBINATORIAL PERIPHERAL ADDRESS DECODER
    // =========================================================================
    always @(*) begin
        psel_uart = 1'b0;
        psel_spi  = 1'b0;
        psel_i2c  = 1'b0;
        psel_pwm  = 1'b0;

        if (bridge_psel) begin
            // Look at high address bits to filter space (0x4000_00XX)
            if (bridge_paddr[31:8] == 24'h4000_00) begin
                case (bridge_paddr[7:4])
                    4'h0: psel_uart = 1'b1; // Range: 0x4000_0000 - 0x4000_000F
                    4'h1: psel_spi  = 1'b1; // Range: 0x4000_0010 - 0x4000_001F
                    4'h2: psel_i2c  = 1'b1; // Range: 0x4000_0020 - 0x4000_002F
                    4'h3: psel_pwm  = 1'b1; // Range: 0x4000_0030 - 0x4000_003F
                    default: ;
                endcase
            end
        end
    end

    // =========================================================================
    // 🔀 PERIPHERAL READ RETURN ROUTING MULTIPLEXER
    // =========================================================================
    always @(*) begin
        case ({psel_pwm, psel_i2c, psel_spi, psel_uart})
            4'b0001: multiplexed_prdata = prdata_uart;
            4'b0010: multiplexed_prdata = prdata_spi;
            4'b0100: multiplexed_prdata = prdata_i2c;
            4'b1000: multiplexed_prdata = prdata_pwm;
            default: multiplexed_prdata = 32'd0;
        endcase
    end

    // Direct logical handshake tracking aggregation
    assign multiplexed_pready = (psel_uart & pready_uart) |
                                 (psel_spi  & pready_spi)  |
                                 (psel_i2c  & pready_i2c)  |
                                 (psel_pwm  & pready_pwm)  |
                                 (!bridge_psel); // Avoid locking up if unmapped address hit

    // =========================================================================
    // 📦 AMBA BUS PERIPHERAL NETWORK CORE INSTANTIATIONS
    // =========================================================================

    // [1] Automotive UART Diagnostics Node
    apb_uart_wrapper #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_peripheral_uart (
        .PCLK   (aclk),
        .PRESETn(aresetn),
        .PADDR  (bridge_paddr),
        .PSEL   (psel_uart),
        .PENABLE(bridge_penable),
        .PWRITE (bridge_pwrite),
        .PWDATA (bridge_pwdata),
        .PRDATA (prdata_uart),
        .PREADY (pready_uart),
        .uart_rx(uart_rx),
        .uart_tx(uart_tx)
    );

    // [2] Dual-CS EEPROM/Display SPI Controller
    apb_spi_wrapper #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_peripheral_spi (
        .PCLK          (aclk),
        .PRESETn       (aresetn),
        .PADDR         (bridge_paddr),
        .PSEL          (psel_spi),
        .PENABLE       (bridge_penable),
        .PWRITE        (bridge_pwrite),
        .PWDATA        (bridge_pwdata),
        .PRDATA        (prdata_spi),
        .PREADY        (pready_spi),
        .spi_sclk      (spi_sclk),
        .spi_mosi      (spi_mosi),
        .spi_miso      (spi_miso),
        .spi_cs_eeprom (spi_cs_eeprom),
        .spi_cs_display(spi_cs_display)
    );

    // [3] Multi-Sensor I2C Polling Bus Controller
    apb_i2c_wrapper #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_peripheral_i2c (
        .PCLK   (aclk),
        .PRESETn(aresetn),
        .PADDR  (bridge_paddr),
        .PSEL   (psel_i2c),
        .PENABLE(bridge_penable),
        .PWRITE (bridge_pwrite),
        .PWDATA (bridge_pwdata),
        .PRDATA (prdata_i2c),
        .PREADY (pready_i2c),
        .scl    (scl),
        .sda    (sda)
    );

    // [4] Actuator Cooling Fan PWM Generator
    apb_pwm_wrapper #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_peripheral_pwm (
        .PCLK       (aclk),
        .PRESETn    (aresetn),
        .PADDR      (bridge_paddr),
        .PSEL       (psel_pwm),
        .PENABLE    (bridge_penable),
        .PWRITE     (bridge_pwrite),
        .PWDATA     (bridge_pwdata),
        .PRDATA     (prdata_pwm),
        .PREADY     (pready_pwm),
        .pwm_fan_out(pwm_fan_out)
    );

endmodule
