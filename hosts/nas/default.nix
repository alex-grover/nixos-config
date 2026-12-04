{
  config,
  inputs,
  lib,
  pkgs,
  name,
  user,
  ...
}:
let
  email = "hello@alexgrover.me";
  shares = {
    media = "/data/media";
    torrents = "/data/torrents";
  };
  vpnIpv4 = "10.2.0.2";
  vpnIpv6 = "2a07:b944::2:2";
  vpnGateway = "10.2.0.1";
  vpnTable = "51820";
  photosDomain = "photos.alexgrover.me";
  backup = {
    dataset = "data/media";
    bucket = "media-backups-260677135963-us-west-2-an";
    region = "us-west-2";
    prefix = "media";
    snapshotPrefix = "zfs-auto-snap_monthly-";
  };
  # Reproduces the ETag S3 assigns to an object streamed with `aws s3 cp -`,
  # which uploads in 8 MiB multipart chunks once the stream reaches 8 MiB.
  backupPartEtag = pkgs.writeScript "backup-part-etag" ''
    #!${pkgs.python3}/bin/python3
    import hashlib
    import sys

    chunk_size = 8 * 1024 * 1024
    digests = []
    size = 0
    while chunk := sys.stdin.buffer.read(chunk_size):
        size += len(chunk)
        digests.append(hashlib.md5(chunk).digest())

    if size < chunk_size:
        print(digests[0].hex() if digests else hashlib.md5(b"").hexdigest())
    else:
        combined = hashlib.md5(b"".join(digests)).hexdigest()
        print(f"{combined}-{len(digests)}")
  '';
  # split --filter target: skips parts a previous interrupted run already uploaded.
  backupUploadPart = pkgs.writeShellScript "backup-upload-part" ''
    set -euo pipefail
    key="$KEY_PREFIX/$FILE"
    if existing=$(aws s3api head-object --bucket "$BUCKET" --key "$key" --query ETag --output text 2>&1); then
      if [ "$(${backupPartEtag})" = "''${existing//\"/}" ]; then
        echo "Skipping $FILE, already uploaded"
        exit 0
      fi
      echo "$FILE in S3 doesn't match this send stream. Delete s3://$BUCKET/$KEY_PREFIX/ and rerun." >&2
      exit 1
    elif [[ $existing == *"(404)"* ]]; then
      exec aws s3 cp --only-show-errors --storage-class DEEP_ARCHIVE - "s3://$BUCKET/$key"
    fi
    echo "Couldn't check whether $FILE is already uploaded: $existing" >&2
    exit 1
  '';
  dashboardServices = [
    {
      name = "Radarr";
      port = 7878;
    }
    {
      name = "Sonarr";
      port = 8989;
    }
    {
      name = "Prowlarr";
      port = 9696;
    }
    {
      name = "Transmission";
      port = 9091;
    }
  ];
in
{
  imports = [
    inputs.disko.nixosModules.disko
    ./disko-config.nix
    ./hardware-configuration.nix
  ];

  age.secrets.backup.file = ../../secrets/backup.age;
  age.secrets.smtp.file = ../../secrets/smtp.age;
  age.secrets.vercel.file = ../../secrets/vercel.age;
  age.secrets.vpn.file = ../../secrets/vpn.age;
  age.secrets.zfs.file = ../../secrets/zfs.age;

  security.acme = {
    acceptTerms = true;
    defaults.email = email;
    defaults.keyType = "ec384";
    certs = lib.genAttrs [ "nas.alexgrover.me" photosDomain ] (_: {
      dnsProvider = "vercel";
      credentialFiles.VERCEL_API_TOKEN_FILE = config.age.secrets.vercel.path;
    });
  };

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.supportedFilesystems = [ "zfs" ];
  boot.zfs.forceImportRoot = false;
  networking.hostId = "cb3aedbe";
  networking.networkmanager.enable = true;
  # Wired only: don't load the MT7921 Wi-Fi driver.
  boot.blacklistedKernelModules = [ "mt7921e" ];

  services.fstrim.enable = true;

  programs.msmtp = {
    enable = true;
    setSendmail = true;
    accounts.default = {
      auth = true;
      tls = true;
      tls_starttls = true;
      host = "smtp.mail.me.com";
      port = 587;
      user = email;
      passwordeval = "cat ${config.age.secrets.smtp.path}";
      from = email;
    };
  };

  services.smartd = {
    enable = true;
    notifications.mail = {
      enable = true;
      sender = email;
      recipient = email;
    };
  };

  services.zfs = {
    autoScrub.enable = true;
    autoSnapshot.enable = true;
    zed = {
      enableMail = true;
      settings = {
        ZED_EMAIL_ADDR = [ email ];
        ZED_EMAIL_PROG = "${pkgs.msmtp}/bin/msmtp";
      };
    };
  };

  services.syncoid = {
    enable = true;
    commonArgs = [ "--no-sync-snap" ];
    commands.media = {
      source = "data/media";
      target = "backup/media";
      sendOptions = "-w";
      recvOptions = "-u";
    };
  };

  systemd.timers.backup.timerConfig = {
    Persistent = true;
    RandomizedDelaySec = "1h";
  };

  systemd.tmpfiles.settings =
    builtins.mapAttrs (_: path: {
      ${path}.z = {
        inherit user;
        group = "users";
        mode = "0755";
      };
    }) shares
    // {
      transmission = {
        "/data/torrents/transmission".z = {
          user = "transmission";
          group = "transmission";
          mode = "2775";
        };
      };
      immich =
        lib.genAttrs
          [
            "/data/media/immich"
            "/data/media/immich/thumbs"
            "/data/media/immich/encoded-video"
          ]
          (_: {
            z = {
              user = "immich";
              group = "immich";
              mode = "0700";
            };
          });
      radarr = {
        "/data/torrents/movies".d = {
          user = "radarr";
          group = "radarr";
          mode = "2775";
        };
      };
      sonarr = {
        "/data/torrents/tv shows".d = {
          user = "sonarr";
          group = "sonarr";
          mode = "2775";
        };
      };
    };

  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        "server string" = name;
        security = "user";
        "server min protocol" = "SMB3";
        "vfs objects" = "fruit streams_xattr";
      };
    }
    // builtins.mapAttrs (_: path: {
      inherit path;
      browseable = "yes";
      writeable = "yes";
      "valid users" = user;
    }) shares;
  };

  services.avahi = {
    enable = true;
    openFirewall = true;
    settings.publish = {
      disable-publishing = false;
      disable-user-service-publishing = false;
      publish-addresses = true;
    };
  };

  services.openssh = {
    hostKeys = [
      {
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
    ];
    settings.KexAlgorithms = [
      "mlkem768x25519-sha256"
      "sntrup761x25519-sha512"
    ];
  };

  services.tailscale = {
    # Remove this override once nixpkgs-unstable ships Tailscale 1.106.3 or newer.
    package = inputs.nixpkgs-master.legacyPackages.${pkgs.stdenv.hostPlatform.system}.tailscale;
    useRoutingFeatures = "server";
    extraSetFlags = [ "--accept-dns=false" ];
  };

  services.adguardhome = {
    enable = true;
    mutableSettings = false;
    openFirewall = true;
  };

  networking.wireguard.interfaces.vpn = {
    ips = [
      "${vpnIpv4}/32"
      "${vpnIpv6}/128"
    ];
    privateKeyFile = config.age.secrets.vpn.path;
    table = vpnTable;
    postSetup =
      let
        ip = "${pkgs.iproute2}/bin/ip";
      in
      ''
        ${ip} rule add from ${vpnIpv4} table ${vpnTable}
        ${ip} -6 rule add from ${vpnIpv6} table ${vpnTable}
        ${ip} route add ${vpnGateway} dev vpn src ${vpnIpv4} || true
      '';
    postShutdown =
      let
        ip = "${pkgs.iproute2}/bin/ip";
      in
      ''
        ${ip} rule del from ${vpnIpv4} table ${vpnTable}
        ${ip} -6 rule del from ${vpnIpv6} table ${vpnTable}
      '';
    peers = [
      {
        publicKey = "R8Of+lrl8DgOQmO6kcjlX7SchP4ncvbY90MB7ZUNmD8=";
        endpoint = "193.148.18.82:51820";
        persistentKeepalive = 25;
        allowedIPs = [
          "0.0.0.0/0"
          "::/0"
        ];
      }
    ];
  };

  services.glance = {
    enable = true;
    settings = {
      branding.hide-footer = true;
      theme = {
        light = false;
        background-color = "220 29 6";
        primary-color = "105 61 62";
        positive-color = "80 65 57";
        negative-color = "357 81 69";
        contrast-multiplier = 1.1;
      };
      pages = [
        {
          name = "Home";
          width = "slim";
          hide-desktop-navigation = true;
          center-vertically = true;
          columns = [
            {
              size = "full";
              widgets = [
                { type = "clock"; }
                {
                  type = "server-stats";
                  servers = [
                    {
                      type = "local";
                      hide-swap = true;
                      mountpoints = {
                        "/" = {
                          name = "Root";
                          hide = false;
                        };
                        "/data/media" = {
                          name = "Media";
                          hide = false;
                        };
                      };
                      hide-mountpoints-by-default = true;
                    }
                  ];
                }
                {
                  type = "monitor";
                  title = "Services";
                  cache = "1m";
                  sites =
                    map (s: {
                      title = s.name;
                      url = "https://nas.alexgrover.me/${lib.toLower s.name}";
                      icon = "di:${lib.toLower s.name}";
                    }) dashboardServices
                    ++ [
                      {
                        title = "Immich";
                        url = "https://${photosDomain}";
                        icon = "di:immich";
                      }
                      {
                        title = "AdGuard Home";
                        url = "https://nas.alexgrover.me/adguard/";
                        icon = "di:adguard-home";
                      }
                    ];
                }
              ];
            }
          ];
        }
      ];
    };
  };

  services.caddy = {
    enable = true;
    virtualHosts.${photosDomain} = {
      useACMEHost = photosDomain;
      extraConfig = ''
        reverse_proxy [::1]:${toString config.services.immich.port}
      '';
    };
    virtualHosts."nas.alexgrover.me" = {
      useACMEHost = "nas.alexgrover.me";
      extraConfig =
        lib.concatMapStrings (s: ''
          handle /${lib.toLower s.name}* {
            reverse_proxy 127.0.0.1:${toString s.port}
          }
        '') dashboardServices
        + ''
          redir /adguard /adguard/

          handle_path /adguard/* {
            reverse_proxy 127.0.0.1:3000 {
              header_down Location "^/(.*)$" "/adguard/$1"
              header_down Set-Cookie "(?i)Path=/" "Path=/adguard/"
            }
          }

          handle {
            reverse_proxy 127.0.0.1:8080
          }
        '';
    };
  };

  networking.firewall.allowedTCPPorts = [
    53
    80
    443
  ];
  networking.firewall.allowedUDPPorts = [ 53 ];
  networking.firewall.trustedInterfaces = [ "vpn" ];

  hardware.graphics.enable = true;

  services.immich = {
    enable = true;
    mediaLocation = "/data/media/immich";
    accelerationDevices = null;
  };

  users.users.immich.extraGroups = [
    "video"
    "render"
  ];

  services.radarr.enable = true;
  services.sonarr.enable = true;
  services.prowlarr.enable = true;

  systemd.services =
    lib.genAttrs
      [
        "transmission"
        "prowlarr"
        "caddy"
        "samba-smbd"
      ]
      (_: {
        after = [ "zfs-mount.service" ];
        requires = [ "zfs-mount.service" ];
      })
    // lib.genAttrs [ "radarr" "sonarr" ] (_: {
      after = [ "zfs-mount.service" ];
      requires = [ "zfs-mount.service" ];
      serviceConfig.UMask = lib.mkForce "0002";
    })
    // {
      immich-server = {
        after = [ "zfs-mount.service" ];
        requires = [ "zfs-mount.service" ];
        unitConfig.RequiresMountsFor = [
          "/data/media/immich/thumbs"
          "/data/media/immich/encoded-video"
        ];
      };

      zfs-mount.restartIfChanged = false;

      backup = {
        description = "Upload raw ZFS send of ${backup.dataset} to S3";
        after = [
          "zfs-mount.service"
          "network-online.target"
        ];
        requires = [ "zfs-mount.service" ];
        wants = [ "network-online.target" ];
        onSuccess = [ "backup-notify@succeeded.service" ];
        onFailure = [ "backup-notify@failed.service" ];
        # zfs-auto-snapshot takes the monthly snapshot at midnight on the 1st.
        startAt = "*-*-01 03:00:00";
        environment = {
          AWS_DEFAULT_REGION = backup.region;
          # Rides out short network drops instead of failing the whole run.
          AWS_RETRY_MODE = "standard";
          AWS_MAX_ATTEMPTS = "10";
        };
        serviceConfig = {
          Type = "oneshot";
          EnvironmentFile = config.age.secrets.backup.path;
          Nice = 19;
          IOSchedulingClass = "idle";
        };
        path = with pkgs; [
          zfs
          awscli2
          coreutils
          gnugrep
        ];
        script = ''
          set -euo pipefail
          dataset=${backup.dataset}
          latest() {
            zfs list -H -t "$1" -o name -s creation "$dataset" | grep -F "${backup.snapshotPrefix}" | tail -n 1
          }

          snap=$(latest snapshot | cut -d@ -f2)
          # Bookmarks mark completed uploads and are the base for the next incremental.
          base=$(latest bookmark || true)

          if [ "$base" = "$dataset#$snap" ]; then
            echo "$dataset@$snap is already uploaded"
            exit 0
          fi

          if [ -n "$base" ]; then
            incremental=(-i "$base")
            kind="incremental-from-''${base#*#}"
          else
            incremental=()
            kind=full
          fi

          export BUCKET=${backup.bucket}
          export KEY_PREFIX="${backup.prefix}/$snap-$kind"
          dest="s3://$BUCKET/$KEY_PREFIX"
          echo "Uploading $dataset@$snap to $dest"

          # Each run regenerates the same stream, so parts from an interrupted run are skipped.
          zfs send -w "''${incremental[@]}" "$dataset@$snap" \
            | split -b 32G -a 5 -d --filter ${backupUploadPart} - part-
          echo "$dataset@$snap $kind" | aws s3 cp --only-show-errors - "$dest/COMPLETE"

          zfs bookmark "$dataset@$snap" "$dataset#$snap"
          echo "Finished $dest"
        '';
      };

      "backup-notify@" = {
        description = "Email backup result (%i)";
        serviceConfig.Type = "oneshot";
        scriptArgs = "%i";
        path = with pkgs; [
          msmtp
          systemd
        ];
        script = ''
          {
            echo "Subject: [${name}] backup $1"
            echo
            journalctl -u backup.service -n 50 --no-pager
          } | msmtp ${email}
        '';
      };

      zfs-load-key-data-media = {
        description = "Load ZFS encryption key for data/media";
        requires = [ "zfs-import-data.service" ];
        after = [ "zfs-import-data.service" ];
        before = [
          "data-media.mount"
          "zfs-mount.service"
        ];
        requiredBy = [
          "data-media.mount"
          "zfs-mount.service"
        ];
        # This runs before local-fs/sysinit via data-media.mount; the default
        # After=sysinit.target creates an ordering cycle with tmpfiles.
        unitConfig.DefaultDependencies = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "zfs-load-key-data-media" ''
            if [ "$(${pkgs.zfs}/bin/zfs get -H -o value keystatus data/media)" = "unavailable" ]; then
              ${pkgs.zfs}/bin/zfs load-key data/media
            fi
          '';
        };
      };
      transmission-natpmp = {
        description = "NAT-PMP port forwarding for Transmission via ProtonVPN";
        after = [
          "wireguard-vpn.service"
          "transmission.service"
        ];
        bindsTo = [ "transmission.service" ];
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Restart = "always";
          RestartSec = 5;
        };
        path = with pkgs; [
          libnatpmp
          gawk
          gnugrep
          config.services.transmission.package
        ];
        script = ''
          while true; do
            port=$(natpmpc -a 1 0 udp 60 -g ${vpnGateway} | grep 'Mapped public port' | awk '{print $4}')
            natpmpc -a 1 0 tcp 60 -g ${vpnGateway} > /dev/null
            [ -n "$port" ] && transmission-remote 127.0.0.1:9091 -p "$port"
            sleep 45
          done
        '';
      };
    };

  users.users.radarr.extraGroups = [ "transmission" ];
  users.users.sonarr.extraGroups = [ "transmission" ];
  users.users.${user}.extraGroups = [
    "radarr"
    "sonarr"
  ];

  services.transmission = {
    enable = true;
    openFirewall = true;
    openRPCPort = true;
    settings = {
      rpc-bind-address = "0.0.0.0";
      rpc-whitelist-enabled = false;
      rpc-host-whitelist-enabled = false;
      bind-address-ipv4 = vpnIpv4;
      bind-address-ipv6 = vpnIpv6;
      download-dir = "/data/torrents/transmission/downloads";
      # Download in place: the NixOS module bind-mounts incomplete-dir separately,
      # so moving finished torrents out of it is a full copy that blocks the daemon.
      incomplete-dir-enabled = false;
      ratio-limit = 0;
      ratio-limit-enabled = true;
      port-forwarding-enabled = false;
      umask = 2;
    };
  };

}
