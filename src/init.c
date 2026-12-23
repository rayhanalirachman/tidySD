/* Registers the routines written in Rust (src/rust). */
#include <Rinternals.h>
#include <R_ext/Rdynload.h>

extern SEXP td_run(SEXP model, SEXP sets, SEXP grid);
extern SEXP td_engine(SEXP model);
extern SEXP td_deriv(SEXP ptr, SEXP t, SEXP y);
extern SEXP td_record(SEXP ptr, SEXP t, SEXP y);
extern SEXP td_static(SEXP ptr, SEXP t, SEXP y);
extern SEXP td_tune(SEXP m, SEXP starts, SEXP runs, SEXP sweeps, SEXP t0);
extern SEXP td_route(SEXP bx, SEXP ln, SEXP o, SEXP done);
extern SEXP td_graph(SEXP bx);
extern SEXP td_quality(SEXP ps, SEXP bx, SEXP from, SEXP to, SEXP soft);
extern SEXP td_stress(SEXP p, SEXP off, SEXP u, SEXP w, SEXP dl, SEXP free, SEXP iters);
extern SEXP td_spread(SEXP p, SEXP bb, SEXP mass);
extern SEXP td_cycles(SEXP from, SEXP to, SEXP max);
extern SEXP td_untangle(SEXP n, SEXP from, SEXP to);
extern SEXP td_cross(SEXP a, SEXP b);
extern SEXP td_through(SEXP s, SEXP u, SEXP v, SEXP bx);

static const R_CallMethodDef calls[] = {
  {"td_run", (DL_FUNC) &td_run, 3},
  {"td_engine", (DL_FUNC) &td_engine, 1},
  {"td_deriv", (DL_FUNC) &td_deriv, 3},
  {"td_record", (DL_FUNC) &td_record, 3},
  {"td_static", (DL_FUNC) &td_static, 3},
  {"td_tune", (DL_FUNC) &td_tune, 5},
  {"td_route", (DL_FUNC) &td_route, 4},
  {"td_graph", (DL_FUNC) &td_graph, 1},
  {"td_quality", (DL_FUNC) &td_quality, 5},
  {"td_stress", (DL_FUNC) &td_stress, 7},
  {"td_spread", (DL_FUNC) &td_spread, 3},
  {"td_cycles", (DL_FUNC) &td_cycles, 3},
  {"td_untangle", (DL_FUNC) &td_untangle, 3},
  {"td_cross", (DL_FUNC) &td_cross, 2},
  {"td_through", (DL_FUNC) &td_through, 4},
  {NULL, NULL, 0}
};

void R_init_tidysd(DllInfo *dll) {
  R_registerRoutines(dll, NULL, calls, NULL, NULL);
  R_useDynamicSymbols(dll, FALSE);
  R_forceSymbols(dll, TRUE);
}
