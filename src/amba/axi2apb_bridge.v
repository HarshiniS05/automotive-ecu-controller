// src/amba/axi2apb_bridge.v
// Standard Synchronous AMBA AXI4-Lite to APB Bridge Interface
module axi2apb_bridge #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32
)(
    // --- Global Clock & Reset ---
    input  wire                    aclk,
    input  wire                    aresetn,

    // --- AXI4-Lite Slave Write Channels ---
    input  wire [ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  wire                    s_axi_awvalid,
    output reg                     s_axi_awready,
    
    input  wire [DATA_WIDTH-1:0]   s_axi_wdata,
    input  wire                    s_axi_wvalid,
    output reg                     s_axi_wready,
    
    output reg  [1:0]              s_axi_bresp,
    output reg                     s_axi_bvalid,
    input  wire                    s_axi_bready,

    // --- AXI4-Lite Slave Read Channels ---
    input  wire [ADDR_WIDTH-1:0]   s_axi_araddr,
    input  wire                    s_axi_arvalid,
    output reg                     s_axi_arready,
    
    output reg  [DATA_WIDTH-1:0]   s_axi_rdata,
    output reg  [1:0]              s_axi_rresp,
    output reg                     s_axi_rvalid,
    input  wire                    s_axi_rready,

    // --- Master AMBA APB Multiplexed Output Interface ---
    output reg  [ADDR_WIDTH-1:0]   paddr,
    output reg                     pwrite,
    output reg                     psel,
    output reg                     penable,
    output reg  [DATA_WIDTH-1:0]   pwdata,
    input  wire [DATA_WIDTH-1:0]   prdata,
    input  wire                    pready
);

    // Bridge State Machine Map
    localparam STATE_IDLE   = 2'd0,
               STATE_SETUP  = 2'd1,
               STATE_ACCESS = 2'd2,
               STATE_RESP   = 2'd3;

    reg [1:0] current_state;
    reg [1:0] next_state;

    // Internal Latch Registers for transaction safety
    reg [ADDR_WIDTH-1:0] latched_addr;
    reg [DATA_WIDTH-1:0] latched_data;
    reg                  latched_write;

    // State Transition Matrix
    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn)
            current_state <= STATE_IDLE;
        else
            current_state <= next_state;
    end

    // Next State Combo Logic
    always @(*) begin
        next_state = current_state;
        case (current_state)
            STATE_IDLE: begin
                if (s_axi_awvalid && s_axi_wvalid)
                    next_state = STATE_SETUP;
                else if (s_axi_arvalid)
                    next_state = STATE_SETUP;
            end
            STATE_SETUP: begin
                next_state = STATE_ACCESS;
            end
            STATE_ACCESS: begin
                if (pready)
                    next_state = STATE_RESP;
            end
            STATE_RESP: begin
                if (latched_write && s_axi_bready)
                    next_state = STATE_IDLE;
                else if (!latched_write && s_axi_rready)
                    next_state = STATE_IDLE;
            end
        endcase
    end

    // Synchronous Protocol Driver Output Logic
    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_awready <= 1'b0;
            s_axi_wready  <= 1'b0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bresp   <= 2'b00;
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rdata   <= {DATA_WIDTH{1'b0}};
            s_axi_rresp   <= 2'b00;
            paddr         <= {ADDR_WIDTH{1'b0}};
            pwrite        <= 1'b0;
            psel          <= 1'b0;
            penable       <= 1'b0;
            pwdata        <= {DATA_WIDTH{1'b0}};
            latched_addr  <= {ADDR_WIDTH{1'b0}};
            latched_data  <= {DATA_WIDTH{1'b0}};
            latched_write <= 1'b0;
        end else begin
            case (current_state)
                STATE_IDLE: begin
                    s_axi_bvalid  <= 1'b0;
                    s_axi_rvalid  <= 1'b0;
                    penable       <= 1'b0;
                    psel          <= 1'b0;

                    if (s_axi_awvalid && s_axi_wvalid) begin
                        s_axi_awready <= 1'b1;
                        s_axi_wready  <= 1'b1;
                        latched_addr  <= s_axi_awaddr;
                        latched_data  <= s_axi_wdata;
                        latched_write <= 1'b1;
                    end else if (s_axi_arvalid) begin
                        s_axi_arready <= 1'b1;
                        latched_addr  <= s_axi_araddr;
                        latched_write <= 1'b0;
                    end
                end

                STATE_SETUP: begin
                    s_axi_awready <= 1'b0;
                    s_axi_wready  <= 1'b0;
                    s_axi_arready <= 1'b0;
                    
                    paddr         <= latched_addr;
                    pwrite        <= latched_write;
                    psel          <= 1'b1; // Raise APB select strobe
                    if (latched_write)
                        pwdata    <= latched_data;
                end

                STATE_ACCESS: begin
                    penable <= 1'b1; // Assert APB enable line to freeze phase
                    if (pready && !latched_write) begin
                        s_axi_rdata <= prdata; // Latch peripheral data
                    end
                end

                STATE_RESP: begin
                    penable <= 1'b0;
                    psel    <= 1'b0;
                    if (latched_write) begin
                        s_axi_bvalid <= 1'b1;
                        s_axi_bresp  <= 2'b00; // Success code OKAY
                    end else begin
                        s_axi_rvalid <= 1'b1;
                        s_axi_rresp  <= 2'b00;
                    end
                end
            endcase
        end
    end

endmodule
