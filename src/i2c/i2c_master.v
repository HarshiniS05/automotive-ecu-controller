// src/i2c/i2c_master.v
// Standard Mode (100 kHz) I2C Master Controller
module i2c_master #(
    parameter CLK_FREQ = 50_000_000,
    parameter I2C_FREQ = 100_000
)(
    input  wire       clk,
    input  wire       rst_n,
    
    // Control / Data Interface
    input  wire       start,
    input  wire       read_write, // 0 = Write, 1 = Read
    input  wire [6:0] addr,
    input  wire [7:0] tx_data,
    output reg  [7:0] rx_data,
    output reg        busy,
    output reg        done,
    output reg        ack_error,  // High if slave fails to ACK

    // Physical I2C Pins
    output reg        scl,
    inout  wire       sda
);

    // Clock Divider for I2C SCL Generation (4x oversampling for FSM quarters)
    localparam SCL_DIV = CLK_FREQ / (I2C_FREQ * 4);
    
    // FSM States
    localparam IDLE      = 4'd0,
               START     = 4'd1,
               ADDR      = 4'd2,
               RW        = 4'd3,
               ACK_ADDR  = 4'd4,
               WRITE     = 4'd5,
               READ      = 4'd6,
               ACK_DATA  = 4'd7,
               STOP      = 4'd8;

    reg [3:0] state;
    reg [15:0] clk_cnt;
    reg [1:0]  sub_step; // Sub-cycle counter (0, 1, 2, 3)
    reg [2:0]  bit_cnt;
    reg [7:0]  saved_addr_rw;
    reg [7:0]  saved_data;
    
    // Tri-state buffer controls for SDA
    reg  sda_out;
    reg  sda_oen; // Output Enable (0 = Drive line LOW, 1 = High-Z / Release line)
    
    // Bidirectional assignment: if oen=1, release line to let pull-up resistors pull it HIGH
    assign sda = sda_oen ? 1'bz : sda_out;

    // --- FSM Logic ---
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= IDLE;
            clk_cnt       <= 0;
            sub_step      <= 0;
            bit_cnt       <= 0;
            saved_addr_rw <= 0;
            saved_data    <= 0;
            rx_data       <= 0;
            busy          <= 0;
            done          <= 0;
            ack_error     <= 0;
            scl           <= 1'b1;
            sda_out       <= 1'b1;
            sda_oen       <= 1'b1; // Release bus
        end else begin
            done <= 1'b0;

            if (state == IDLE) begin
                busy <= 1'b0;
                scl  <= 1'b1;
                sda_out <= 1'b1;
                sda_oen <= 1'b1;
                
                if (start) begin
                    busy          <= 1'b1;
                    ack_error     <= 1'b0;
                    saved_addr_rw <= {addr, read_write};
                    saved_data    <= tx_data;
                    state         <= START;
                    clk_cnt       <= 0;
                    sub_step      <= 0;
                end
            end else begin
                // Oversampling clock divider
                if (clk_cnt >= SCL_DIV - 1) begin
                    clk_cnt  <= 0;
                    sub_step <= sub_step + 1;

                    case (state)
                        START: begin
                            // Sub-steps 0..3 define the sequence: SDA drops while SCL stays HIGH
                            if (sub_step == 0) begin sda_oen <= 1'b0; sda_out <= 1'b1; scl <= 1'b1; end
                            if (sub_step == 1) begin sda_out <= 1'b0; end // Drop SDA
                            if (sub_step == 3) begin scl <= 1'b0; bit_cnt <= 3'd6; state <= ADDR; end // FIXED: 3'd6 keeps index in bounds
                        end

                        ADDR: begin
                            // SCL Low (step 0), Change SDA (step 1), SCL High (step 2), Sample (step 3)
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin 
                                sda_oen <= 1'b0; 
                                sda_out <= saved_addr_rw[bit_cnt + 1]; // Safely fetches indexes 7 down to 1
                            end
                            if (sub_step == 2) begin scl <= 1'b1; end
                            if (sub_step == 3) begin 
                                if (bit_cnt == 0) state <= RW;
                                else bit_cnt <= bit_cnt - 1;
                            end
                        end

                        RW: begin
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin sda_out <= saved_addr_rw[0]; end // Read/Write selection bit
                            if (sub_step == 2) begin scl <= 1'b1; end
                            if (sub_step == 3) begin state <= ACK_ADDR; end
                        end

                        ACK_ADDR: begin
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin sda_oen <= 1'b1; end // Release SDA so slave can drive it
                            if (sub_step == 2) begin scl <= 1'b1; end
                            if (sub_step == 3) begin 
                                if (sda == 1'b1) ack_error <= 1'b1; // Error if slave failed to ground line
                                bit_cnt <= 3'd7;
                                state <= saved_addr_rw[0] ? READ : WRITE;
                            end
                        end

                        WRITE: begin
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin sda_oen <= 1'b0; sda_out <= saved_data[bit_cnt]; end
                            if (sub_step == 2) begin scl <= 1'b1; end
                            if (sub_step == 3) begin 
                                if (bit_cnt == 0) state <= ACK_DATA;
                                else bit_cnt <= bit_cnt - 1;
                            end
                        end

                        READ: begin
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin sda_oen <= 1'b1; end // Insulate master driver to read
                            if (sub_step == 2) begin scl <= 1'b1; end
                            if (sub_step == 3) begin 
                                rx_data[bit_cnt] <= sda; // Capture bit directly from pin
                                if (bit_cnt == 0) state <= ACK_DATA;
                                else bit_cnt <= bit_cnt - 1;
                            end
                        end

                        ACK_DATA: begin
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin 
                                // Master sends ACK (0) on read to keep going, or NACK (1) on final read
                                sda_oen <= saved_addr_rw[0] ? 1'b0 : 1'b1; 
                                sda_out <= 1'b1; // Send NACK by default to finish single transaction
                            end
                            if (sub_step == 2) begin scl <= 1'b1; end
                            if (sub_step == 3) begin state <= STOP; end
                        end

                        STOP: begin
                            if (sub_step == 0) begin scl <= 1'b0; end
                            if (sub_step == 1) begin sda_oen <= 1'b0; sda_out <= 1'b0; end // Step down SDA while SCL low
                            if (sub_step == 2) begin scl <= 1'b1; end                       // Drive SCL high
                            if (sub_step == 3) begin 
                                sda_out <= 1'b1; // Release SDA to high while SCL is high -> STOP complete
                                done    <= 1'b1;
                                state   <= IDLE;
                            end
                        end
                    endcase
                end else begin
                    clk_cnt <= clk_cnt + 1;
                end
            end
        end
    end

endmodule
