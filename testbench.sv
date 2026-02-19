class transaction;
    rand bit din;
    bit dout;
    
    function transaction copy();
        copy = new();
        copy.din = this.din;
        copy.dout = this.dout;
    endfunction
    
    function void display(input string tag);
        $display("[%s] : din = %0b, dout = %0b", tag, din, dout);
    endfunction
    
endclass

//Generator class

class generator;
    transaction tr;
    
    mailbox #(transaction) gen2drv;
    mailbox #(transaction) gen2scb;
    
    event sconext; //To sensce the completion of scoreboard
    event done; //Specifies completion when requested number of stimulues is applied
    
    int count; //counts the no stumilus applied
    
    function new(mailbox #(transaction) gen2drv, mailbox #(transaction) gen2scb);
        this.gen2drv = gen2drv;
        this.gen2scb = gen2scb;
        
        tr = new();//Creating an object for transaction
    
    endfunction
    
    task run();
        repeat(count) //generates random stimuls for count no times
        begin
            assert(tr.randomize())
            else $error("[GEN] : Randomization failed");
            
            gen2drv.put(tr.copy); //sending a copy of transaction to drv and scb
            gen2scb.put(tr.copy);
            
            tr.display("GEN"); //displaying the generated random stmili
            
            @(sconext); //wait for score board to finish comparision
        end
        
        -> done; //trigger done after all stmili is applied
        
    endtask

endclass


//Driver Class

class driver;
    transaction tr;
    mailbox #(transaction) gen2drv;
    
    virtual dff_if vif;
    
    function new(mailbox #(transaction) gen2drv);
        this.gen2drv = gen2drv;
    endfunction
    
    task reset();
        vif.rst <= 1'b1;
        repeat(5) @(posedge vif.clk); //wait for 5 clocks to get reset 
        
        vif.rst <= 1'b0;
        
        @(posedge vif.clk);//Just wait for one more clk for reset to get stablized
        
        $display("[DRV] : reset completed");
        
    endtask
    
    task run(); //Task to send stmili to DUT
        forever 
        begin
            gen2drv.get(tr); //Get stmuli from transaction class
            vif.din <= tr.din;
            
            @(posedge vif.clk); //wait for one clk cycle
            tr.display("DRV"); //Display the information of which stmuli is updated to DUT
            vif.din <= 1'b0; //Set again the inp to 0
            @(posedge vif.clk); //Wait for one more clk
        end
        
    endtask
    
endclass

//Monitor class

class monitor;
    transaction tr;
    mailbox #(transaction) mon2scb;
    
    virtual dff_if vif;
    
    function new(mailbox #(transaction) mon2scb);
        this.mon2scb = mon2scb;
    endfunction
    
    task run(); //To send data to scb
        tr = new();
        
        forever 
        begin
            repeat(2) @(posedge vif.clk); //wait for 2 clk before sending data to scb
            tr.dout = vif.dout; //send the diut from DUT to transaction
            
            mon2scb.put(tr); //Put data to mailbox for scb
            
            tr.display("MON");
        
        end
        
    endtask
    
endclass

//SCOREBOARD

class scoreboard;
transaction tr;
transaction trref;//object for reference

mailbox #(transaction) mon2scb;
mailbox #(transaction) gen2drv;

event sconext; //event to trigger completoin of scoreboard work

function new(mailbox #(transaction) mon2scb, mailbox #(transaction) gen2drv);
    this.mon2scb = mon2scb;
    this.gen2drv = gen2drv;
endfunction

task run();
    forever
    begin
        gen2drv.get(trref);
        mon2scb.get(tr);
        
        tr.display("sco");
        tr.display("REF");
        
        if(tr.dout == trref.din)
            $display("[SCO] Data Matched");
        else
            $display("[SCO] Data MisS Matched");
            
        ->sconext;//Gives this signal that completion of scoreboard work
                
    
    end
    
endtask


endclass

//Envirnoment class

class environment;
    generator gen;
    driver drv;
    monitor mon;
    scoreboard scb;
    
    event next; //Event to signal communication between generator and scb
    
    mailbox #(transaction) gen2drv;
    mailbox #(transaction) mon2scb;
    mailbox #(transaction) gen2scb;
    
    virtual dff_if vif;
    
    function new(virtual dff_if vif);
        gen2drv = new();
        gen2scb = new();
        mon2scb = new();
        
        gen = new(gen2drv, gen2scb);
        drv = new(gen2drv);
        mon = new(mon2scb);
      scb = new(mon2scb, gen2scb);
        
        this.vif = vif;
        drv.vif = this.vif;
        mon.vif = this.vif;
        
        gen.sconext = next; //set communication event between gen and scb
        scb.sconext = next; //set communication event between scb and gen
        
    endfunction
    
    task pre_test();
        drv.reset(); //Performs reset
    endtask
    
    task test();
        fork
            gen.run();
            drv.run();
            mon.run();
            scb.run();
        join_any
    endtask
    
    task post_test();
      wait(gen.done.triggered); //Wait for generator to complete its work
        $finish();
    endtask
    
    task run();
        pre_test();
        test();
        post_test();
    endtask
    
endclass

module tb;
    dff_if vif();
    
    dff dut(vif);
    
    initial
    begin
        vif.clk <= 0;
    end
    
    always #10 vif.clk = ~vif.clk;
    
    environment env;
    
    initial
    begin
        env = new(vif);
        env.gen.count = 30;
        env.run();
    end
    
    
    
endmodule










