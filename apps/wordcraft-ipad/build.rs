fn main() {
    println!("cargo:rerun-if-changed=src/lib.rs");
    println!("cargo:rerun-if-env-changed=WORDCRAFT_SWIFT_OUT");
    if let Some(output) = std::env::var_os("WORDCRAFT_SWIFT_OUT") {
        swift_bridge_build::parse_bridges(["src/lib.rs"]).write_all_concatenated(output, "WordCraftBridge");
    }
}
