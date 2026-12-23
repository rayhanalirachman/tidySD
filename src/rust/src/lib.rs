//! The numerical half of tidysd: running models and laying out diagrams.
//! `src/init.c` registers the `td_*` functions with R.
mod engine;
mod expr;
mod par;
mod place;
mod r;
mod rng;
mod route;
mod tune;
mod val;
