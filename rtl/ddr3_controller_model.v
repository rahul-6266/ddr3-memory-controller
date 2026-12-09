`timescale 1ns/1ps

module ddr3_controller_model #(
    parameter integer BANK_BITS  = 2,
    parameter integer ROW_BITS   = 4,
    parameter integer COL_BITS   = 4,
    parameter integer DATA_WIDTH = 32,
    parameter integer T_INIT     = 4,
    parameter integer T_RCD      = 2,
    parameter integer T_RP       = 2,
    parameter integer T_CAS      = 2,
    parameter integer T_REFI     = 32,
    parameter integer T_RFC      = 3
) (
    input  wire                                  clk,
    input  wire                                  rst_n,
    input  wire                                  req_valid,
    input  wire                                  req_we,
    input  wire [BANK_BITS+ROW_BITS+COL_BITS-1:0] req_addr,
    input  wire [DATA_WIDTH-1:0]                 req_wdata,
    output wire                                  req_ready,
    output reg  [DATA_WIDTH-1:0]                 rdata,
    output reg                                   rvalid,
    output reg                                   init_done,
    output reg  [2:0]                            ddr_cmd,
    output reg  [BANK_BITS-1:0]                  ddr_bank,
    output reg  [ROW_BITS-1:0]                   ddr_addr,
    output reg  [DATA_WIDTH-1:0]                 ddr_wdata,
    input  wire [DATA_WIDTH-1:0]                 ddr_rdata
);
    localparam [2:0] CMD_NOP = 3'd0, CMD_ACT = 3'd1, CMD_RD = 3'd2, CMD_WR = 3'd3,
                     CMD_PRE = 3'd4, CMD_REF = 3'd5, CMD_MRS = 3'd6;

    localparam [3:0] S_INIT_WAIT = 4'd0, S_INIT_PRE = 4'd1, S_INIT_REF = 4'd2, S_INIT_MRS = 4'd3,
                     S_IDLE = 4'd4, S_PRE = 4'd5, S_ACT = 4'd6, S_RW = 4'd7,
                     S_CAS_WAIT = 4'd8, S_REF_PRE = 4'd9, S_REF_WAIT = 4'd10;

    localparam integer NUM_BANKS = 1 << BANK_BITS;

    reg [3:0]            state;
    reg [7:0]            timer, ref_cnt;
    reg                  ref_pending;
    reg                  bank_open [0:NUM_BANKS-1];
    reg [ROW_BITS-1:0]   open_row  [0:NUM_BANKS-1];
    reg                  cur_we;
    reg [BANK_BITS-1:0]  cur_bank;
    reg [ROW_BITS-1:0]   cur_row;
    reg [COL_BITS-1:0]   cur_col;
    reg [DATA_WIDTH-1:0] cur_wdata;

    assign req_ready = init_done && (state == S_IDLE) && !ref_pending;

    integer b;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_INIT_WAIT; timer <= T_INIT[7:0]; ref_cnt <= 0; ref_pending <= 0; init_done <= 0;
            rvalid <= 0; rdata <= 0; ddr_cmd <= CMD_NOP; ddr_bank <= 0; ddr_addr <= 0; ddr_wdata <= 0;
            cur_we <= 0; cur_bank <= 0; cur_row <= 0; cur_col <= 0; cur_wdata <= 0;
            for (b = 0; b < NUM_BANKS; b = b + 1) begin bank_open[b] <= 0; open_row[b] <= 0; end
        end else begin
            ddr_cmd <= CMD_NOP; rvalid <= 0;
            if (init_done) begin
                if (ref_cnt >= T_REFI[7:0]) begin ref_cnt <= 0; ref_pending <= 1; end
                else ref_cnt <= ref_cnt + 1'b1;
            end

            case (state)
                S_INIT_WAIT: if (timer == 0) begin ddr_cmd <= CMD_PRE; timer <= T_RP[7:0]; state <= S_INIT_PRE; end else timer <= timer - 1'b1;
                S_INIT_PRE:  if (timer == 0) begin ddr_cmd <= CMD_REF; timer <= T_RFC[7:0]; state <= S_INIT_REF; end else timer <= timer - 1'b1;
                S_INIT_REF:  if (timer == 0) begin ddr_cmd <= CMD_MRS; timer <= 8'd1; state <= S_INIT_MRS; end else timer <= timer - 1'b1;
                S_INIT_MRS:  if (timer == 0) begin init_done <= 1; state <= S_IDLE; end else timer <= timer - 1'b1;

                S_IDLE: begin
                    if (ref_pending) begin
                        ddr_cmd <= CMD_PRE;
                        for (b = 0; b < NUM_BANKS; b = b + 1) bank_open[b] <= 0;
                        timer <= T_RP[7:0]; state <= S_REF_PRE;
                    end else if (req_valid) begin
                        cur_we <= req_we;
                        cur_bank <= req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS];
                        cur_row  <= req_addr[ROW_BITS+COL_BITS-1 : COL_BITS];
                        cur_col  <= req_addr[COL_BITS-1 : 0];
                        cur_wdata <= req_wdata;
                        if (bank_open[req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS]] &&
                            (open_row[req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS]] == req_addr[ROW_BITS+COL_BITS-1 : COL_BITS])) begin
                            state <= S_RW;
                        end else if (bank_open[req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS]]) begin
                            ddr_cmd <= CMD_PRE; ddr_bank <= req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS];
                            bank_open[req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS]] <= 0;
                            timer <= T_RP[7:0]; state <= S_PRE;
                        end else begin
                            ddr_cmd <= CMD_ACT; ddr_bank <= req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS];
                            ddr_addr <= req_addr[ROW_BITS+COL_BITS-1 : COL_BITS];
                            bank_open[req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS]] <= 1;
                            open_row[req_addr[BANK_BITS+ROW_BITS+COL_BITS-1 : ROW_BITS+COL_BITS]]  <= req_addr[ROW_BITS+COL_BITS-1 : COL_BITS];
                            timer <= T_RCD[7:0]; state <= S_ACT;
                        end
                    end
                end

                S_PRE: if (timer == 0) begin
                    ddr_cmd <= CMD_ACT; ddr_bank <= cur_bank; ddr_addr <= cur_row;
                    bank_open[cur_bank] <= 1; open_row[cur_bank] <= cur_row;
                    timer <= T_RCD[7:0]; state <= S_ACT;
                end else timer <= timer - 1'b1;

                S_ACT: if (timer == 0) state <= S_RW; else timer <= timer - 1'b1;

                S_RW: begin
                    ddr_bank <= cur_bank; ddr_addr <= cur_col;
                    if (cur_we) begin ddr_cmd <= CMD_WR; ddr_wdata <= cur_wdata; state <= S_IDLE; end
                    else        begin ddr_cmd <= CMD_RD; timer <= T_CAS[7:0]; state <= S_CAS_WAIT; end
                end

                S_CAS_WAIT: if (timer == 0) begin rdata <= ddr_rdata; rvalid <= 1; state <= S_IDLE; end else timer <= timer - 1'b1;
                S_REF_PRE:  if (timer == 0) begin ddr_cmd <= CMD_REF; timer <= T_RFC[7:0]; state <= S_REF_WAIT; end else timer <= timer - 1'b1;
                S_REF_WAIT: if (timer == 0) begin ref_pending <= 0; state <= S_IDLE; end else timer <= timer - 1'b1;
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
