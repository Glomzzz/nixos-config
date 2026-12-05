{ lib, micro }:
assert lib.assertMsg (micro.version == "2.0.15") "The motion adapter requires micro 2.0.15";
micro.overrideAttrs (old: {
  pname = "micro-motion";
  patches = (old.patches or []) ++ [./motion.patch];
  # Install only the dedicated editor. Do not register an alternate desktop entry
  # or install a second executable named `micro`.
  postInstall = ''
    mkdir -p "$man"
    mv "$out/bin/micro" "$out/bin/micro-motion"
  '';
  passthru = builtins.removeAttrs (old.passthru or {}) ["wrapper" "tests"];
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    cp ${./motion_test.go} internal/action/motion_test.go
    go test ./internal/action -run ^TestPilotMotionBindings$
    runHook postCheck
  '';
  meta = old.meta // { mainProgram = "micro-motion"; };
})
