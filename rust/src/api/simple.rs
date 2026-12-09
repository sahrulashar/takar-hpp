#[flutter_rust_bridge::frb(sync)] // Mode sinkron, cukup untuk demo Fase 0
pub fn greet(name: String) -> String {
    format!("Halo, {name}! Pesan ini dikirim dari Rust.")
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    // Utilitas bawaan FRB (logger, panic handler)
    flutter_rust_bridge::setup_default_user_utils();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn greet_menyapa_dengan_nama() {
        assert_eq!(
            greet("Takar".to_string()),
            "Halo, Takar! Pesan ini dikirim dari Rust."
        );
    }
}
