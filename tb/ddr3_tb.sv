`timescale 1ns/1ps

module ddr3_tb;
    localparam integer BANK_BITS = 2, ROW_BITS = 4, COL_BITS = 4, DATA_WIDTH = 32;
    localparam integer T_CAS = 2;

    reg         clk = 0, rst_n = 0, req_valid = 0, req_we = 0;
    reg  [9:0]  req_addr = 0;
    reg  [31:0] req_wdata = 0;
    wire [31:0] ddr_rdata;
    wire        req_ready, rvalid, init_done;
    wire [31:0] rdata, ddr_wdata;
    wire [2:0]  ddr_cmd;
    wire [1:0]  ddr_bank;
    wire [3:0]  ddr_addr;

    always #5 clk = ~clk;
    initial begin #300000; $display("FAIL [TIMEOUT]"); $fatal(1); end

    ddr3_controller_model #(
        .BANK_BITS(BANK_BITS), .ROW_BITS(ROW_BITS), .COL_BITS(COL_BITS),
        .DATA_WIDTH(DATA_WIDTH), .T_CAS(T_CAS)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .req_valid(req_valid), .req_we(req_we), .req_addr(req_addr), .req_wdata(req_wdata),
        .req_ready(req_ready), .rdata(rdata), .rvalid(rvalid), .init_done(init_done),
        .ddr_cmd(ddr_cmd), .ddr_bank(ddr_bank), .ddr_addr(ddr_addr),
        .ddr_wdata(ddr_wdata), .ddr_rdata(ddr_rdata)
    );

    reg [31:0] dram [0:3][0:15][0:15];
    reg [31:0] ref_mem [0:1023];
    reg [3:0]  active_row [0:3];
    reg        bank_act [0:3];
    reg [31:0] cas_pipe [0:T_CAS];
    integer    ref_count = 0, b, r, c;

    assign ddr_rdata = cas_pipe[T_CAS-1];

    always @(posedge clk) begin
        if (!rst_n) begin
            for (b = 0; b < 4; b = b + 1) begin bank_act[b] <= 0; active_row[b] <= 0; end
        end else begin
            for (b = T_CAS; b > 0; b = b - 1) cas_pipe[b] <= cas_pipe[b-1];

            case (ddr_cmd)
                3'd1: begin bank_act[ddr_bank] <= 1; active_row[ddr_bank] <= ddr_addr; end
                3'd2: begin
                    if (!bank_act[ddr_bank]) begin $display("FAIL: RD on closed bank"); $fatal(1); end
                    cas_pipe[0] <= dram[ddr_bank][active_row[ddr_bank]][ddr_addr];
                end
                3'd3: begin
                    if (!bank_act[ddr_bank]) begin $display("FAIL: WR on closed bank"); $fatal(1); end
                    dram[ddr_bank][active_row[ddr_bank]][ddr_addr] <= ddr_wdata;
                end
                3'd4: for (b = 0; b < 4; b = b + 1) bank_act[b] <= 0;
                3'd5: ref_count <= ref_count + 1;
                default: ;
            endcase
        end
    end

    task do_write(input [9:0] addr, input [31:0] data);
        begin
            @(negedge clk); while (!req_ready) @(negedge clk);
            req_valid = 1; req_we = 1; req_addr = addr; req_wdata = data;
            @(posedge clk); @(negedge clk); req_valid = 0;
            ref_mem[addr] = data;
        end
    endtask

    task do_read_check(input [9:0] addr);
        begin
            @(negedge clk); while (!req_ready) @(negedge clk);
            req_valid = 1; req_we = 0; req_addr = addr;
            @(posedge clk); @(negedge clk); req_valid = 0;
            while (!rvalid) @(posedge clk);
            if (rdata !== ref_mem[addr]) begin
                $display("FAIL addr=0x%03h got=0x%08h exp=0x%08h", addr, rdata, ref_mem[addr]);
                $fatal(1);
            end
        end
    endtask

    integer i, seed = 32'hD333_2027;
    reg [9:0] rand_a [0:23];
    initial begin
        $dumpfile("ddr3_tb.vcd"); $dumpvars(0, ddr3_tb);
        for (i = 0; i < 1024; i = i + 1) ref_mem[i] = 0;
        for (b = 0; b < 4; b = b + 1)
            for (r = 0; r < 16; r = r + 1)
                for (c = 0; c < 16; c = c + 1) dram[b][r][c] = 0;

        rst_n = 0; repeat (3) @(posedge clk); @(negedge clk); rst_n = 1;
        while (!init_done) @(posedge clk);

        for (i = 0; i < 24; i = i + 1) begin
            seed = seed * 32'h41C6_4E6D + 32'h3039;
            rand_a[i] = seed[9:0];
            do_write(rand_a[i], {seed[15:0], ~seed[31:16]});
        end
        for (i = 0; i < 24; i = i + 1) do_read_check(rand_a[i]);

        if (ref_count < 2) $fatal(1);
        $display("ALL DDR3 CONTROLLER TESTS PASSED (24 multi-bank R/W + %0d refreshes verified)", ref_count);
        $finish;
    end
endmodule
