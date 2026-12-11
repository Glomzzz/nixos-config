# Refuses to activate this configuration on another machine. Evaluation is pure, so any
# x86_64-linux machine can evaluate and build it; switch-to-configuration (switch, boot,
# test, dry-activate) first compares the running machine's DMI with this laptop's.
# Read on the laptop: sys_vendor "ASUSTeK COMPUTER INC.",
# product_name "ROG Zephyrus G16 GU605MY_GU605MY".
# The check runs under bash with the caller's PATH, so it uses builtins only.
{
  system.preSwitchChecks.zephyrusDmi = ''
    dmi=/sys/class/dmi/id
    vendor=""
    product=""
    if [[ -r $dmi/sys_vendor ]]; then vendor=$(<"$dmi/sys_vendor"); fi
    if [[ -r $dmi/product_name ]]; then product=$(<"$dmi/product_name"); fi
    if [[ $vendor != "ASUSTeK COMPUTER INC." || $product != *GU605* ]]; then
      echo "This configuration is for the ASUS Zephyrus G16 (GU605); this machine reports '$vendor' / '$product'." >&2
      exit 1
    fi
  '';
}
