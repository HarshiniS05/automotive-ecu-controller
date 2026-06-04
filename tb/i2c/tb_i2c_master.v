`timescale 1ns/1ps

module tb_i2c_master;

    reg       clk = 0;
    reg       rst_n = 0;
    reg       start = 0;
    reg       read_write = 0;
    reg [6:0] addr = 0;
    reg [7:0] tx_data = 0;

    wire [7:0] rx_data;
    wire       busy;
    wire       done;
    wire       ack_error;
    wire       scl;
    wire       sda;

    pullup(scl);
    pullup(sda);

    always #10 clk = ~clk;

    i2c_master #(
        .CLK_FREQ(50_000_000),
        .I2C_FREQ(100_000)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .read_write(read_write),
        .addr(addr),
        .tx_data(tx_data),
        .rx_data(rx_data),
        .busy(busy),
        .done(done),
        .ack_error(ack_error),
        .scl(scl),
        .sda(sda)
    );

    // =========================================================================
    // 📡 FIXED HARDWARE EMULATOR: External Temperature Sensor (Addr: 0x3A)
    // =========================================================================
    reg sda_slave_drive; 
    assign sda = sda_slave_drive ? 1'b0 : 1'bz;

    integer bit_idx;
    reg [7:0] captured_byte;
    reg [7:0] mock_temp;
    
    initial begin
        sda_slave_drive = 0;
        forever begin
            @(negedge sda);
            if (scl == 1'b1) begin
                captured_byte = 0;
                for (bit_idx = 7; bit_idx >= 0; bit_idx = bit_idx - 1) begin
                    @(posedge scl);
                    captured_byte[bit_idx] = sda;
                end
                
                if (captured_byte[7:1] == 7'h3A) begin
                    $display("[SENSOR MODEL] Match! Addressed with R/W = %b", captured_byte[0]);
                    
                    // 9th Clock Cycle: Generate Address ACK
                    @(negedge scl);
                    sda_slave_drive = 1'b1; 
                    
                    if (captured_byte[0] == 1'b0) begin
                        // MASTER WRITE MODE
                        @(negedge scl);
                        sda_slave_drive = 1'b0; // Release ACK
                        
                        captured_byte = 0;
                        for (bit_idx = 7; bit_idx >= 0; bit_idx = bit_idx - 1) begin
                            @(posedge scl);
                            captured_byte[bit_idx] = sda;
                        end
                        $display("[SENSOR MODEL] Received Data Byte from Master: 0x%02X", captured_byte);
                        
                        @(negedge scl);
                        sda_slave_drive = 1'b1; // Data ACK
                        @(negedge scl);
                        sda_slave_drive = 1'b0;
                    end else begin
                        // MASTER READ MODE
                        mock_temp = 8'h5E;
                        
                        // Move to next edge and immediately drive MSB (Bit 7)
                        @(negedge scl);
                        sda_slave_drive = !mock_temp[7]; 
                        
                        // Shift out remaining bits (6 down to 0)
                        for (bit_idx = 6; bit_idx >= 0; bit_idx = bit_idx - 1) begin
                            @(negedge scl);
                            sda_slave_drive = !mock_temp[bit_idx];
                        end
                        
                        // Release line for Master NACK/STOP phase
                        @(negedge scl);
                        sda_slave_drive = 0; 
                    end
                end
            end
        end
    end

    // =========================================================================
    // 🎬 MAIN TEST SEQUENCE
    // =========================================================================
    initial begin
        $dumpfile("sim/waveforms/tb_i2c.vcd");
        $dumpvars(0, tb_i2c_master);

        #50;
        rst_n = 1;
        #100;

        // Test 1: Write Mode
        $display("\n--- Test 1: Initiating I2C Master Write to Sensor 0x3A ---");
        @(posedge clk);
        addr       = 7'h3A;
        read_write = 1'b0;
        tx_data    = 8'h2C;
        start      = 1'b1;
        
        @(posedge clk);
        start      = 1'b0;

        @(posedge done);
        if (ack_error) 
            $display("[FAIL] Sensor failed to acknowledge transaction!");
        else 
            $display("[PASS] Write sequence successfully acknowledged by sensor.");

        #5000;

        // Test 2: Read Mode
        $display("\n--- Test 2: Initiating I2C Master Read from Sensor 0x3A ---");
        @(posedge clk);
        addr       = 7'h3A;
        read_write = 1'b1;
        start      = 1'b1;
        
        @(posedge clk);
        start      = 1'b0;

        @(posedge done);
        if (!ack_error && rx_data == 8'h5E)
            $display("[PASS] Successfully read Engine Temperature: 0x%02X (94 C)", rx_data);
        else
            $display("[FAIL] Read data match failed! Got: 0x%02X", rx_data);

        #5000;
        $display("\n=== ALL I2C TESTS COMPLETED OVER BUS ===");
        $finish;
    end

endmodule
