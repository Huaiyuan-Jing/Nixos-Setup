# During migration, stage Lanzaboote's garbage collection away from the live
# ESP. Publish signed files without removing the installer's recovery assets.
{config, lib, pkgs, ...}: let
  cfg = config.boot.lanzaboote;
  esp = config.boot.loader.efi.efiSysMountPoint;
in {
  boot.loader.external.installHook = lib.mkForce (pkgs.writeShellScript "desktop-preserving-lanzaboote" ''
    set -euo pipefail
    umask 077
    export PATH=${lib.makeBinPath [pkgs.coreutils pkgs.diffutils pkgs.findutils pkgs.util-linux pkgs.sbsigntool]}:$PATH
    [ "$(id -u)" = 0 ]
    [ "$(findmnt -n -o UUID --mountpoint ${lib.escapeShellArg esp})" = 25A7-A2B2 ]
    install -d -m 0700 /var/backups/desktop-boot
    work=$(mktemp -d /var/backups/desktop-boot/deploy.XXXXXXXX)
    mkdir "$work/original" "$work/staged"
    cp -r ${esp}/. "$work/original/"
    (cd "$work/original"; find . -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum) > "$work/original.sha256"
    (cd ${esp}; sha256sum --status -c "$work/original.sha256")
    echo "Verified pre-deployment ESP backup: $work/original"
    # Reuse signed generations instead of re-signing identical stubs with a
    # new signing timestamp. Cleanup by the installer is confined to staged/.
    cp -r "$work/original/EFI" "$work/staged/"
    ${cfg.installCommand} \
      --public-key ${cfg.publicKeyFile} --private-key ${cfg.privateKeyFile} \
      --protected-system /run/booted-system \
      "$work/staged" /nix/var/nix/profiles/system-*-link
    shopt -s nullglob
    stubs=("$work/staged"/EFI/Linux/*.efi)
    [ "''${#stubs[@]}" -ge 2 ]
    for file in "$work/staged/EFI/systemd/systemd-bootx64.efi" \
        "$work/staged/EFI/BOOT/BOOTX64.EFI" "''${stubs[@]}"; do
      sbverify --cert ${cfg.publicKeyFile} "$file"
    done
    # Originals are never removed. Only the two signed managers and menu
    # settings may replace existing content; payloads/stubs are content-addressed.
    while IFS= read -r -d "" file; do
      relative="''${file#"$work/staged/"}"
      case "$relative" in
        EFI/systemd/systemd-bootx64.efi|EFI/BOOT/BOOTX64.EFI|loader/loader.conf) ;;
        *)
          if [ -e "${esp}/$relative" ]; then cmp "$file" "${esp}/$relative"; fi
          ;;
      esac
    done < <(find "$work/staged" -type f -print0)
    cp -r "$work/staged"/. ${esp}/
    sync -f ${esp}
    while IFS= read -r -d "" file; do
      relative="''${file#"$work/staged/"}"
      cmp "$file" "${esp}/$relative"
    done < <(find "$work/staged" -type f -print0)
    while IFS= read -r -d "" file; do
      relative="''${file#"$work/original/"}"
      case "$relative" in
        EFI/systemd/systemd-bootx64.efi|EFI/BOOT/BOOTX64.EFI|loader/loader.conf) ;;
        *) cmp "$file" "${esp}/$relative";;
      esac
    done < <(find "$work/original" -type f -print0)
    echo "PASS: signed boot installed; installer recovery assets retained; no EFI variables changed."
  '');
}
