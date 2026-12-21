cask "kstep-desktop" do
  # version and sha256 are rewritten by scripts/update-formula.py, driven by
  # .github/workflows/update-formula.yml, when a kstep-lang/kSTEP release carries a notarised
  # kSTEP-<version>.dmg (ADR-0142 there). 0.0.0 with the all-zero checksum is a deliberate
  # placeholder: no release has a notarised dmg yet. While version is 0.0.0 the cask is disabled
  # (disable! below); the first update removes that line.
  version "0.9.3"
  sha256 "cec963171b6f38abc4cbb4651cd4f84a8f624d95eaea071f2a20515a5c8f8747"

  url "https://github.com/kstep-lang/kSTEP/releases/download/v#{version}/kSTEP-#{version}.dmg"
  name "kSTEP"
  desc "Script editor for STEP (ISO 10303) models written in a typed Kotlin DSL"
  homepage "https://kstep.dev/"

  depends_on arch: :arm64
  depends_on :macos

  app "kSTEP.app"

  zap trash: "~/Library/Application Support/kSTEP"

  caveats <<~EOS
    API keys for the AI providers are kept in the macOS Keychain
    (service names dev.kstep.desktop.ai.<provider>); `brew uninstall --zap` does not remove them.
  EOS
end
