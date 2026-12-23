// Same as Verilator's generated main, plus saving the coverage data.
// The output file is chosen with +COVFILE=<path>.
#include <memory>
#include <string>
#include "verilated.h"
#include "verilated_cov.h"
#include "Vtb_core.h"

int main(int argc, char** argv) {
    const std::unique_ptr<VerilatedContext> ctx{new VerilatedContext};
    ctx->traceEverOn(true);
    ctx->commandArgs(argc, argv);
    const std::unique_ptr<Vtb_core> top{new Vtb_core{ctx.get()}};

    while (!ctx->gotFinish()) {
        top->eval();
        if (!top->eventsPending()) break;
        ctx->time(top->nextTimeSlot());
    }
    top->final();

    const std::string arg = ctx->commandArgsPlusMatch("COVFILE=");
    ctx->coveragep()->write(arg.empty() ? "coverage.dat" : arg.substr(9).c_str());
    return 0;
}
