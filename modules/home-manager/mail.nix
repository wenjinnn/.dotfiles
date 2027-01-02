{
  lib,
  inputs,
  pkgs,
  config,
  me,
  ...
}:
let
  username = me.username;
  gmail = me.mail.gmail;
  outlook = me.mail.outlook;
  rex = inputs.rex.packages.${pkgs.stdenv.hostPlatform.system}.rex;
  # for the follow script will be used in systemd unit, so we don't use ${sops_secrets} here
  sops_secrets = config.home.sessionVariables.SOPS_SECRETS;
  mutt_oauth2 = "${pkgs.neomutt}/share/neomutt/oauth2/mutt_oauth2.py";
  # outlook token setup
  outlook_oauth2_token_path = "${config.home.homeDirectory}/.cache/neomutt/${outlook}.tokens";
  init_outlook_oauth2_token = pkgs.writeShellScript "init_outlook_oauth2_token" ''
    export GPG_TTY=$(tty)
    ${mutt_oauth2} ${outlook_oauth2_token_path} \
    --verbose \
    --authorize \
    --provider microsoft \
    --encryption-pipe="gpg --encrypt --default-recipient-self" \
    --client-id "$(sops exec-env ${sops_secrets} 'echo -e $OUTLOOK_CLIENT_ID')" \
    --client-secret "" \
    --authflow localhostauthcode \
    --email ${outlook}
  '';
  outlook_oauth2_token = pkgs.writeShellScript "outlook_oauth2_token" ''
    export GPG_TTY=$(tty)
    ${mutt_oauth2} ${outlook_oauth2_token_path}
  '';
  # gmail token setup
  gmail_oauth2_token_path = "${config.home.homeDirectory}/.cache/neomutt/${gmail}.tokens";
  init_gmail_oauth2_token = pkgs.writeShellScript "init_gmail_oauth2_token" ''
    export GPG_TTY=$(tty)
    ${mutt_oauth2} ${gmail_oauth2_token_path} \
    --verbose \
    --authorize \
    --provider google \
    --encryption-pipe="gpg --encrypt --default-recipient-self" \
    --client-id "$(sops exec-env ${sops_secrets} 'echo -e $GMAIL_CLIENT_ID')" \
    --client-secret "$(sops exec-env ${sops_secrets} 'echo -e $GMAIL_CLIENT_SECRET')" \
    --authflow localhostauthcode \
    --email ${gmail}
  '';
  gmail_oauth2_token = pkgs.writeShellScript "gmail_oauth2_token" ''
    export GPG_TTY=$(tty)
    ${mutt_oauth2} ${gmail_oauth2_token_path}
  '';
  mail_notify = pkgs.writeShellScript "mail_notify" ''
    account="$1"
    ${pkgs.notmuch}/bin/notmuch new
    new_count=$(${pkgs.notmuch}/bin/notmuch count tag:unread and folder:$account/Inbox)
    if [ "$new_count" -gt 0 ]; then
      ${pkgs.libnotify}/bin/notify-send "New mail ($new_count messages):" "$account"
    fi
  '';
  open_html = pkgs.writeShellScript "open_html" ''
    if [[ -n "''${REX_BLOCK:-}" ]]; then
      exec ${lib.getExe rex} open "$1"
    fi
    exec ${pkgs.xdg-utils}/bin/xdg-open "$1"
  '';
in
{
  home.file = {
    ".local/bin/igot".source = init_gmail_oauth2_token;
    ".local/bin/ioot".source = init_outlook_oauth2_token;
  };

  accounts = {
    contact = {
      basePath = "Contacts";
      accounts = {
        personal = {
          khal = {
            enable = true;
            addresses = [ outlook ];
          };
          khard = {
            enable = true;
            type = "discover";
          };
          remote = {
            type = "carddav";
            url = "http://nextcloud.ts.${me.domain}/remote.php/dav/";
            userName = me.username;
            passwordCommand = [
              "${lib.getExe pkgs.sops}"
              "exec-env"
              "${sops_secrets}"
              "echo $NEXTCLOUD_USER_PASS"
            ];
          };
          vdirsyncer = {
            enable = true;
            collections = [
              "contacts"
              "z-app-generated--contactsinteraction--recent"
              "z-server-generated--system"
            ];
          };
        };
      };
    };
    calendar = {
      basePath = "Calendars";
      accounts = {
        personal = {
          primary = true;
          primaryCollection = "personal";
          khal = {
            enable = true;
            addresses = [ outlook ];
            type = "discover";
          };
          remote = {
            type = "caldav";
            url = "http://nextcloud.ts.${me.domain}/remote.php/dav/";
            userName = me.username;
            passwordCommand = [
              "${lib.getExe pkgs.sops}"
              "exec-env"
              "${sops_secrets}"
              "echo $NEXTCLOUD_USER_PASS"
            ];
          };
          vdirsyncer = {
            enable = true;
            collections = [
              "personal"
              # "contact_birthdays"
            ];
            # conflictResolution = "local wins";
            metadata = [
              "color"
              "displayname"
            ];
          };
        };
        chinaholidays = {
          khal = {
            enable = true;
            readOnly = true;
          };
          remote = {
            type = "http";
            url = "https://yangh9.github.io/ChinaCalendar/calendar.ics";
          };
          vdirsyncer = {
            enable = true;
            # collections = [
            #   "personal"
            #   "contact_birthdays"
            # ];
            # conflictResolution = "local wins";
          };
        };
        lunar = {
          khal = {
            enable = true;
            readOnly = true;
          };
          remote = {
            type = "http";
            url = "https://yangh9.github.io/ChinaCalendar/cal_lunar.ics";
          };
          vdirsyncer = {
            enable = true;
          };
        };
      };
    };

    email.accounts = {
      ${outlook} = {
        realName = "${username}";
        userName = "${outlook}";
        address = "${outlook}";
        primary = true;
        maildir.path = "${outlook}";
        neomutt = {
          enable = true;
          mailboxName = "${outlook}";
        };
        notmuch.enable = true;
        passwordCommand = "${outlook_oauth2_token}";
        imapnotify = {
          enable = true;
          boxes = [ "Inbox" ];
          onNotify = "${pkgs.offlineimap}/bin/offlineimap -a ${outlook}";
          extraConfig = {
            xoAuth2 = true;
          };
        };
        imap = {
          host = "outlook.office365.com";
          tls.enable = true;
          port = 993;
        };
        smtp = {
          host = "smtp-mail.outlook.com";
          port = 587;
          tls.enable = true;
          tls.useStartTls = true;
        };
        offlineimap = {
          enable = true;
          postSyncHookCommand = "${mail_notify} ${outlook}";
          extraConfig = {
            remote = {
              remotepasseval = false;
              auth_mechanisms = "XOAUTH2";
              oauth2_request_url = "https://login.microsoftonline.com/common/oauth2/v2.0/token";
              oauth2_client_id_eval = ''get_output("sops exec-env ${sops_secrets} 'echo -e $OUTLOOK_CLIENT_ID'")'';
              oauth2_client_secret = "";
              oauth2_access_token_eval = ''get_output("${outlook_oauth2_token}")'';
            };
          };
        };
        msmtp = {
          enable = true;
          extraConfig = {
            auth = "xoauth2";
            passwordeval = "${outlook_oauth2_token}";
          };
        };
      };
      ${gmail} = {
        realName = "${username}";
        userName = "${gmail}";
        address = "${gmail}";
        maildir.path = "${gmail}";
        neomutt = {
          enable = true;
          mailboxName = "${gmail}";
        };
        notmuch.enable = true;
        passwordCommand = "${gmail_oauth2_token}";
        imapnotify = {
          enable = true;
          boxes = [ "Inbox" ];
          onNotify = "${pkgs.offlineimap}/bin/offlineimap -a ${gmail}";
          extraConfig = {
            xoAuth2 = true;
          };
        };
        imap = {
          host = "imap.gmail.com";
          tls.enable = true;
          port = 993;
        };
        smtp = {
          host = "smtp.gmail.com";
          port = 587;
          tls.enable = true;
          tls.useStartTls = true;
        };
        offlineimap = {
          enable = true;
          postSyncHookCommand = "${mail_notify} ${gmail}";
          extraConfig = {
            account = {
              synclabels = "yes";
            };
            local = {
              type = "GmailMaildir";
              nametrans = ''
                lambda foldername: re.sub ('Inbox', 'INBOX', foldername)
              '';
            };
            remote = {
              type = "Gmail";
              remotepasseval = false;
              auth_mechanisms = "XOAUTH2";
              oauth2_request_url = "https://oauth2.googleapis.com/token";
              oauth2_client_id_eval = ''get_output("sops exec-env ${sops_secrets} 'echo -e $GMAIL_CLIENT_ID'")'';
              oauth2_client_secret_eval = ''get_output("sops exec-env ${sops_secrets} 'echo -e $GMAIL_CLIENT_SECRET'")'';
              oauth2_access_token_eval = ''get_output("${gmail_oauth2_token}")'';
              nametrans = ''
                lambda foldername: re.sub ('INBOX', 'Inbox', foldername)
              '';
              folderfilter = "lambda foldername: foldername not in ['[Gmail]/All Mail']";
            };
          };
        };
        msmtp = {
          enable = true;
          extraConfig = {
            auth = "xoauth2";
            passwordeval = "${gmail_oauth2_token}";
          };
        };
      };
      # local mail box for read rss source
      ${username} = {
        realName = "${username}";
        userName = "${username}";
        address = "${username}@nixos.com";
        maildir.path = "${username}";
        neomutt = {
          enable = true;
          mailboxName = "${username}";
        };
        notmuch.enable = true;
        passwordCommand = "";
        imap = {
          host = "localhost";
        };
        smtp = {
          host = "localhost";
        };
      };
    };
  };

  programs = {
    khal.enable = true;
    vdirsyncer.enable = true;
    neomutt = {
      enable = true;
      vimKeys = true;
      extraConfig = ''
        # set virtual-mailboxes (generate by home manager) as default mailbox
        set spoolfile = "My INBOX"

        # set Unread virtual-mailboxes
        virtual-mailboxes "Unread" "notmuch://?query=tag:unread"

        # khard integration
        set query_command = "echo %s | xargs khard email --parsable --"
        macro index,pager A "<pipe-message> khard add-email<enter>" "Add sender to Khard"

        # disable auto-view
        unauto_view "*"

        # Quote
        color body brightcyan default "^[>].*"

        # Link
        color body brightyellow default "(https?|ftp)://[^ ]+"

        # Code block start and end
        color body cyan default "^\`\`\`.*$"

        # mail address
        color body yellow default "[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}"

        # Patch mail highlight, copied from https://github.com/neomutt/dyk/issues/13
        # Diff changes
        color body brightgreen default "^[+].*"
        color body brightred   default "^[-].*"

        # Diff file
        color body green       default "^[-][-][-] .*"
        color body green       default "^[+][+][+] .*"

        # Diff header
        color body green       default "^diff .*"
        color body green       default "^index .*"

        # Diff chunk
        color body cyan        default "^@@ .*"

        # Linked issue
        color body brightgreen default "^(close[ds]*|fix(e[ds])*|resolve[sd]*):* *#[0-9]+$"

        # Credit
        color body brightwhite default "(signed-off|co-authored)-by: .*"
      '';
    };
    notmuch = {
      enable = true;
      settings = {
        new = {
          ignore = [
            "/.*[.](tmp|lock|bak)$/"
            "/Trash/"
          ];
        };
      };
    };
    khard.enable = true;
    msmtp.enable = true;
    offlineimap = {
      enable = true;
      pythonFile = ''
        import subprocess

        def get_output(cmd):
            return subprocess.check_output(cmd, shell=True).decode('utf8')
      '';
    };
  };

  services = {
    vdirsyncer.enable = true;
    imapnotify = {
      enable = true;
      path = with pkgs; [
        coreutils
        python3
        libnotify
        offlineimap
        gnupg
        notmuch
        sops
      ];
    };
  };
  home.file = {
    ".mailcap".text = ''
      audio/*; xdg-open %s

      image/*; xdg-open %s

      application/msword; xdg-open %s
      application/pdf; xdg-open %s
      application/postscript ; xdg-open %s

      application/x-gunzip; xdg-open %s
      application/x-tar-gz; xdg-open %s

      text/html; ${open_html} "%s" ; nametemplate=%s.html
      text/plain; $EDITOR %s ; needsterminal
    '';
  };

}
