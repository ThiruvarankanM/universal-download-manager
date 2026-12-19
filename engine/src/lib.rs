//! Persistent HTTP transfer engine shared by the CLI and desktop clients.
pub mod model;
mod queue;
mod store;
mod transfer;
pub use queue::Queue;
