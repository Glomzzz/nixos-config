// Firefox part of the motion-key standard (ryzome decisions 0024 and 0026), appended to mozilla.cfg by
// modules/home/programs/browser.nix. It maps resource://motionkeys/ to the directory of the modules next to this
// file (@dir@ is replaced at build time) and starts them. keyd (dotfiles/motion/keyd-apps.json) turns C-h, C-j and
// M-a into C-S-F1, C-S-F2 and C-S-F3, which the modules handle.
try {
  const motionKeysRes = Services.io
    .getProtocolHandler("resource")
    .QueryInterface(Components.interfaces.nsIResProtocolHandler);
  motionKeysRes.setSubstitution("motionkeys", Services.io.newURI("file://@dir@/"));
  ChromeUtils.importESModule("resource://motionkeys/MotionKeys.sys.mjs").init();
} catch (e) {
  Components.utils.reportError(e);
}
