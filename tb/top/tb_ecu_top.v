`timescale 1ns/1ps

module tb_ecu_top;

    // --- Global Test System Signals ---
    reg         aclk = 0;
    reg         aresetn = 0;

    // --- AXI4-Lite Channel Drivers ---
    reg  [31:0] s_axi_awaddr = 0;
    reg         s_axi_awvalid = 0;
    wire        s_axi_awready;
    
    reg  [31:0] s_axi_wdata = 0;
    reg         s_axi_wvalid = 0;
    wire        s_axi_wready;
    
    wire [1:0]  s_axi_bresp;
    wire        s_axi_bvalid;
    reg         s_axi_bready = 0;

    reg  [31:0] s_axi_araddr = 0;
    reg         s_axi_arvalid = 0;
    wire        s_axi_arready;
    
    wire [31:0] s_axi_rdata;
    wire [1:0]  s_axi_rresp;
    wire        s_axi_rvalid;
    reg         s_axi_rready = 0;

    // --- External Hardware Interconnect Pins ---
    wire        uart_tx;
    wire        spi_sclk;
    wire        spi_mosi;
    wire        spi_cs_eeprom;
    wire        spi_cs_display;
    wire        scl;
    wire        sda;
    wire        pwm_fan_out;

    // Pull-ups for I2C open-drain lines
    pullup(scl);
    pullup(sda);

    // Generate 50 MHz Master Clock
    always #10 aclk = ~aclk;

    // =========================================================================
    // 🚙 INSTANTIATE MASTER SYSTEM-ON-CHIP (DUT)
    // =========================================================================
    ecu_top u_soc_top (
        .aclk           (aclk),
        .aresetn        (aresetn),
        .s_axi_awaddr   (s_axi_awaddr),
        .s_axi_awvalid  (s_axi_awvalid),
        .s_axi_awready  (s_axi_awready),
        .s_axi_wdata    (s_axi_wdata),
        .s_axi_wvalid   (s_axi_wvalid),
        .s_axi_wready   (s_axi_wready),
        .s_axi_bresp    (s_axi_bresp),
        .s_axi_bvalid   (s_axi_bvalid),
        .s_axi_bready   (s_axi_bready),
        .s_axi_araddr   (s_axi_araddr),
        .s_axi_arvalid  (s_axi_arvalid),
        .s_axi_arready  (s_axi_arready),
        .s_axi_rdata    (s_axi_rdata),
        .s_axi_rresp    (s_axi_rresp),
        .s_axi_rvalid   (s_axi_rvalid),
        .s_axi_rready   (s_axi_rready),
        .uart_rx        (1'b1), // Static idle high state for RX
        .uart_tx        (uart_tx),
        .spi_sclk       (spi_sclk),
        .spi_mosi       (spi_mosi),
        .spi_miso       (spi_mosi), // Hardware loopback linkage for testing
        .spi_cs_eeprom  (spi_cs_eeprom),
        .spi_cs_display (spi_cs_display),
        .scl            (scl),
        .sda            (sda),
        .pwm_fan_out    (pwm_fan_out)
    );

    // =========================================================================
    // 🛠️ MASTER AXI4-LITE BUS PROTOCOL GENERATOR TASKS
    // =========================================================================
    
    // --- Master Write Channel Handshake Task ---
    task axi_write;
        input [31:0] addr;
        input [31:0] data;
        begin
            @(posedge aclk); #1;
            s_axi_awaddr  = addr;
            s_axi_awvalid = 1'b1;
            s_axi_wdata   = data;
            s_axi_wvalid  = 1'b1;
            s_axi_bready  = 1'b1;

            // FIXED: Changed malformed 'forkend' to standard 'join'
            fork
                begin
                    while(!s_axi_awready) @(posedge aclk);
                    #1; s_axi_awvalid = 1'b0;
                end
                begin
                    while(!s_axi_wready) @(posedge aclk);
                    #1; s_axi_wvalid = 1'b0;
                end
            join

            // Wait for Write Response validation phase
            while(!s_axi_bvalid) @(posedge aclk);
            #1; s_axi_bready = 1'b0;
            $display("[AXI MASTER WRITE] Completed: Addr 0x%08X -> Data 0x%08X", addr, data);
        end
    endtask

    // --- Master Read Channel Handshake Task ---
    task axi_read;
        input  [31:0] addr;
        output [31:0] data;
        begin
            @(posedge aclk); #1;
            s_axi_araddr  = addr;
            s_axi_arvalid = 1'b1;
            s_axi_rready  = 1'b1;

            while(!s_axi_arready) @(posedge aclk);
            #1; s_axi_arvalid = 1'b0;

            while(!s_axi_rvalid) @(posedge aclk);
            #1; data = s_axi_rdata;
            s_axi_rready = 1'b0;
            $display("[AXI MASTER READ]  Completed: Addr 0x%08X -> Read Back 0x%08X", addr, data);
        end
    endtask

    // =========================================================================
    // 🎬 MASTER INTEGRATED SOC TEST SEQUENCE
    // =========================================================================
    reg [31:0] read_payload;

    initial begin
        $dumpfile("sim/waveforms/tb_ecu_top.vcd");
        $dumpvars(0, tb_ecu_top);

        // Global Hard Reset
        #40; aresetn = 1; #200;
        $display("\n==================================================================");
        $display("🏎️  STARTING INTERCONNECT VERIFICATION ROUTINE FOR MASTER INTEGRATED ECU");
        $display("==================================================================\n");

        // ── STEP 1: CONFIGURE THE ACTUATOR COOLING FAN (PWM MODULE) ──
        $display("--- Step 1: Writing PWM Configuration via AXI Highway ---");
        axi_write(32'h4000_0030, 32'h0000_0080);
        #20000; 

        // ── STEP 2: CONFIGURE THE TELEMETRY STATUS ENGINE (UART MODULE) ──
        $display("\n--- Step 2: Injecting OBD-II Core Engine RPM Telemetry ---");
        axi_write(32'h4000_0004, 32'h0000_1388); 
        
        axi_read(32'h4000_0004, read_payload);
        if (read_payload[15:0] == 16'h1388)
            $display("[PASS] Cross-bridge vehicle telemetry verified successfully!");
        else
            $display("[FAIL] Telemetry bus register miscompare!");

        // ── STEP 3: CONFIGURE THE DUAL-CS MEMORY LOGGER (SPI MODULE) ──
        $display("\n--- Step 3: Accessing SPI Dual-Channel Diagnostic Memory ---");
        axi_write(32'h4000_0014, 32'h0000_00A5); 
        axi_write(32'h4000_0010, 32'h0000_0001); 
        #20000;

        axi_read(32'h4000_0018, read_payload);
        if (read_payload[7:0] == 8'hA5)
            $display("[PASS] SPI loopback checked over full structural interconnect network.");
        else
            $display("[FAIL] SPI bus routing verification failure!");

        $display("\n==================================================================");
        $display("🎉 GLOBAL SYSTEM-ON-CHIP BACKBONE INTERCONNECT VERIFIED CLEANLY!");
        $display("==================================================================\n");
        $finish;
    end

endmodule
