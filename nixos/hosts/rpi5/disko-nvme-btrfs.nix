{
  config,
  lib,
  me,
  ...
}:

let
  nvmeDevice = "/dev/disk/by-id/nvme-PM991_NVMe_Samsung_128GB__S50CNE1MB11462";
  hddBtrfsUuid = "1bd8d40f-237f-4328-9528-0fc3b68ac59c";

  firmwarePartition = {
    label = "RPI5_NVME_FIRMWARE";
    priority = 1;
    type = "0700";
    attributes = [ 0 ];
    size = "1024M";
    content = {
      type = "filesystem";
      format = "vfat";
      mountpoint = "/boot/firmware";
      mountOptions = [
        "noatime"
        # "noauto"
        # "x-systemd.automount"
        # "x-systemd.idle-timeout=1min"
      ];
    };
  };

  espPartition = {
    label = "RPI5_NVME_ESP";
    priority = 2;
    type = "EF00";
    attributes = [ 2 ];
    size = "1024M";
    content = {
      type = "filesystem";
      format = "vfat";
      mountpoint = "/boot";
      mountOptions = [
        "noatime"
        # "noauto"
        # "x-systemd.automount"
        # "x-systemd.idle-timeout=1min"
        "umask=0077"
      ];
    };
  };
in
{
  # Only the identified NVMe is declared as a Disko disk. The existing HDD is
  # mounted below as an existing filesystem; Disko must never format it.
  disko.devices.disk.nvme0 = {
    type = "disk";
    device = nvmeDevice;
    content = {
      type = "gpt";
      partitions = {
        FIRMWARE = firmwarePartition;
        ESP = espPartition;
        system = {
          label = "RPI5_NVME_SYSTEM";
          type = "8305";
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [
              "--label"
              "rpi5-nvme-system"
            ];
            postCreateHook =
              let
                thisBtrfs = config.disko.devices.disk.nvme0.content.partitions.system.content;
                device = thisBtrfs.device;
                subvolumes = thisBtrfs.subvolumes;
                rootSubvolume = subvolumes."/rootfs";
                rootPath = lib.strings.normalizePath "/${rootSubvolume.name}";
              in
              ''
                set -euo pipefail
                MNTPOINT=$(mktemp -d)
                mount ${device} "$MNTPOINT" -o subvolid=5
                trap 'umount "$MNTPOINT"; rmdir "$MNTPOINT"' EXIT
                if ! btrfs subvolume show "$MNTPOINT${rootPath}-blank" > /dev/null 2>&1; then
                  btrfs subvolume snapshot -r "$MNTPOINT${rootPath}" "$MNTPOINT${rootPath}-blank"
                fi
              '';
            subvolumes = {
              "/rootfs" = {
                mountpoint = "/";
                mountOptions = [
                  "compress=zstd:1"
                  "noatime"
                ];
              };
              "/nix" = {
                mountpoint = "/nix";
                mountOptions = [
                  "compress=zstd:1"
                  "noatime"
                ];
              };
              "/home" = {
                mountpoint = "/home";
                mountOptions = [
                  "compress=zstd:1"
                  "noatime"
                ];
              };
              "/log" = {
                mountpoint = "/var/log";
                mountOptions = [
                  "compress=zstd:1"
                  "noatime"
                ];
              };
            };
          };
        };
      };
    };
  };

  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [
      "/"
      "/mnt/data"
    ];
  };

  fileSystems = {
    # Mount the existing HDD's top-level Btrfs tree. This is intentionally not
    # part of disko.devices and must not be formatted during migration.
    "/mnt/data" = {
      device = "/dev/disk/by-uuid/${hddBtrfsUuid}";
      fsType = "btrfs";
      options = [
        "noatime"
        "subvolid=5"
      ];
    };

    # Preserve existing service and Samba paths while keeping media on HDD.
    # K3s, including the registry local PV, stays on the NVMe root subvolume.
    "/home/${me.username}/Videos" = {
      device = "/mnt/data/Videos";
      fsType = "none";
      options = [ "bind" ];
      depends = [ "/mnt/data" ];
    };
    "/home/${me.username}/Music" = {
      device = "/mnt/data/Music";
      fsType = "none";
      options = [ "bind" ];
      depends = [ "/mnt/data" ];
    };

    # Mount early enough in the boot process so no logs will be lost.
    "/var/log".neededForBoot = true;
  };
}
