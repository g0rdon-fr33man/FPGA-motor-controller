// Один канал шагового двигателя: STEP / DIR / EN
// Скважность STEP = 50 %.
module stepper_channel #(
    parameter CLK_HZ = 50_000_000
)(
    input  wire        clk,
    input  wire        rst_n,

    input  wire        load,        // загрузить новую команду
    input  wire        en_in,
    input  wire        dir_in,
    input  wire [15:0] freq_in,     
    input  wire [31:0] count_in,    

    output reg         step,
    output reg         dir,
    output reg         drv_en,      
    output wire        busy
);
    reg [31:0] acc;
    reg [31:0] remain;
    reg        inf;
    reg        run;
    reg [15:0] freq_in_r;   // частота, зафиксированная при загрузке команды

    assign busy = run;

    // тик с частотой 2*freq: step переключается на каждом тике
    wire [31:0] acc_next = acc + {14'd0, freq_in_r, 1'b0};
    wire        tick     = (acc_next >= CLK_HZ);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc <= 0; remain <= 0; inf <= 0; run <= 0;
            step <= 0; dir <= 0; drv_en <= 0; freq_in_r <= 0;
        end else if (load) begin
            drv_en    <= en_in;
            dir       <= dir_in;
            freq_in_r <= freq_in;
            acc       <= 0;
            step      <= 1'b0;
            remain    <= count_in;
            inf       <= (count_in == 32'd0);
            run       <= en_in && (freq_in != 16'd0);
        end else if (run) begin
            acc <= tick ? (acc_next - CLK_HZ) : acc_next;
            if (tick) begin
                if (!step) begin                 // передний фронт STEP = новый шаг
                    step <= 1'b1;
                    if (!inf) remain <= remain - 1'b1;
                end else begin                   // задний фронт
                    step <= 1'b0;
                    if (!inf && remain == 32'd0) run <= 1'b0;   // все шаги выданы
                end
            end
        end
    end
endmodule
