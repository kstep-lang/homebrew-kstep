class Kstep < Formula
  desc "STEP (ISO 10303) as a typed Kotlin DSL, with OpenCascade geometry"
  homepage "https://kstep.dev"
  version "0.0.0"
  license "Apache-2.0"

  # The url/sha256 lines and the version above are rewritten by scripts/update-formula.py, driven by
  # .github/workflows/update-formula.yml after a kstep-lang/kSTEP release has published the native
  # archives (ADR-0100 in kstep-lang/kSTEP). 0.0.0 and the all-zero checksums are deliberate
  # placeholders: there is no release with native archives yet, so this formula installs nothing
  # until the first update has run.
  #
  # The archives contain the CLI jars and the two JNI bridge libraries only. OpenCascade is not
  # shipped (LGPL, linked dynamically) and Java is not shipped; both come from Homebrew.

  on_macos do
    on_arm do
      url "https://github.com/kstep-lang/kSTEP/releases/download/v0.0.0/kstep-0.0.0-macos-aarch64-native.zip"
      sha256 "0000000000000000000000000000000000000000000000000000000000000000"
    end
  end

  on_linux do
    on_intel do
      # Unverified: built on Ubuntu 26.04 against the distro OCCT; Linuxbrew may fail on glibc/libstdc++ symbol versions.
      url "https://github.com/kstep-lang/kSTEP/releases/download/v0.0.0/kstep-0.0.0-linux-x86-64-native.zip"
      sha256 "0000000000000000000000000000000000000000000000000000000000000000"
    end
  end

  depends_on "opencascade"
  depends_on "openjdk@21"

  # No preserve_rpath: the OCCT bridge carries absolute /opt/homebrew/opt/opencascade/lib install
  # names plus its own @rpath id and is unsigned, so Homebrew may re-sign it ad hoc after relinking.

  def install
    libexec.install Dir["*"]
    chmod 0755, libexec/"bin/kstep"
    # java_home_env, not overridable_java_home_env: a user's JAVA_HOME pointing at JDK 17 would break the launcher.
    env = Language::Java.java_home_env("21")
    env[:KSTEP_OCCT_LIB_DIR] = Formula["opencascade"].opt_lib if OS.linux?
    (bin/"kstep").write_env_script libexec/"bin/kstep", env
  end

  test do
    out = shell_output("#{bin}/kstep --version")
    assert_match "kstep #{version}", out
    assert_match(/^occt: available 7\.9/, out)

    (testpath/"box.kstep.kts").write <<~KTS
      val appCtx = applicationContext { application = "configuration control" }.getOrThrow()
      val prodCtx =
          productContext {
              name = "engineering"
              frameOfReference = appCtx
              disciplineType = "mechanical"
          }.getOrThrow()
      val defCtx =
          productDefinitionContext {
              name = "engineering"
              frameOfReference = appCtx
              lifeCycleStage = "design"
          }.getOrThrow()
      val part =
          product("BOX-001") {
              name = "Box"
              frameOfReference = setOf(prodCtx)
          }.getOrThrow()
      val prodFormation = productDefinitionFormation("BOX-001-F") { ofProduct = part }.getOrThrow()
      val definition =
          productDefinition("BOX-001-D") {
              formation = prodFormation
              frameOfReference = defCtx
          }.getOrThrow()
      val box = OcctKernel.makeBox(20.0, 30.0, 40.0)

      stepFile(fileName = "box.step") {
          root(definition)
          shape(definition, box)
      }
    KTS

    system bin/"kstep", "render", "box.kstep.kts", "--format", "stl", "--out", "box.stl"
    assert_operator (testpath/"box.stl").size, :>, 0

    system bin/"kstep", "export", "box.kstep.kts", "--require-geometry", "--out", "box.step"
    assert_match "MANIFOLD_SOLID_BREP", (testpath/"box.step").read
  end
end
