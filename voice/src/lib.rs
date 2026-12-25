//! On-device speech to text for NepType. Audio goes in through a session and one raw
//! transcript comes out; what is written into a document is the typing engine's work.
//! The C interface and its rules are in shared/include/neptype_voice.h.
mod ffi;
mod gate;
mod memory;
mod model;
#[doc(hidden)] // the fixture runner makes other sample rates with it
pub mod resample;
mod runtime;
mod session;
#[cfg(test)]
mod tests;
pub use ffi::*;
