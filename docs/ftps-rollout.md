# FTPS rollout and Willfine T4.0-CG check

## Runtime model

- FTPS uses explicit TLS (`AUTH TLS`) on the existing FTP control port 21.
- FTP and FTPS share the current vsftpd listener, passive ports, per-camera directories, and directory bridge. The existing FTP users do not require TLS and keep their current login behavior.
- The provisioner writes a per-user vsftpd rule requiring TLS for both FTPS control and data connections. The directory bridge routes both methods through `/api/ingest` with the existing `ftp` source label, so deduplication, EXIF handling, storage, and AI processing remain unchanged.
- FTPS passwords are encrypted with AES-256-GCM by the Hetzner provisioner before being stored in `camera_ingest_configs.ftps_password_encrypted`. The random 256-bit encryption key is held only in `/opt/venaris-worker/.env.provisioner` (mode 0600). The API returns the generated password once for camera setup and does not read it back from Supabase.
- The TLS certificate and private key stay in the host's Let's Encrypt directory. Do not copy either key into Supabase, Vercel variables, or this repository.

## Server enablement

1. Confirm `cams.venaris.io` resolves to the current Hetzner server and that its certificate is valid for this exact host name. If the certificate lives elsewhere, set `FTPS_TLS_CERT_FILE` and `FTPS_TLS_KEY_FILE` before running the installer.
2. Deploy the updated `ftp-provisioner.mjs`, `ftps-credentials.mjs`, and `ftpdir-bridge.mjs` to `/opt/venaris-worker`.
3. As root, run `infrastructure/hetzner-worker/ftps/setup-vsftpd-ftps.sh`. It preserves a timestamped backup of `/etc/vsftpd.conf`, configures explicit TLS without forcing it for existing FTP users, creates the provisioner encryption key if missing, and installs the Let's Encrypt renewal hook.
4. Open firewall TCP 21 and the existing passive range 40000-40100. No additional listener or passive range is needed.
5. Restart `venaris-ftp-provisioner` after deploying the code so it can process the FTPS action. The existing FTP directory bridge service continues to run and will now poll both `ftp` and `ftps` rows.
6. Configure the application server variables `FTPS_PUBLIC_HOST=cams.venaris.io` and `FTPS_PUBLIC_PORT=21`, then deploy the updated application.

The installer checks for an existing readable certificate and private key and fails before changing vsftpd if either is missing. To roll back the listener configuration, restore the backup path printed by the installer and restart `vsftpd`.

## Willfine T4.0-CG end-to-end check

1. Create a test camera with method **FTPS**, vendor **X-VIEW** (Willfine hardware), and an unused IMEI only if one is available. The form accepts IMEI for any method; ZEISS + SMTP requires one.
2. Configure the camera with server `cams.venaris.io`, port `21`, the returned account and password, FTPS explicit TLS, passive mode, and remote directory `/`.
3. Trigger a test photo. Confirm it appears under `/data/ftp-ingest/<technical_name>/inbox`, then is moved to `processed` after successful ingestion.
4. Confirm the FTPS config reaches `provisioning_status='ready'`, the ingest batch source is `ftp`, and the image proceeds through the same asset, EXIF, and AI workflow as an FTP test image.
5. Repeat one upload to verify the existing SHA-256 deduplication behavior and check `journalctl -u venaris-ftpdir-bridge` plus `journalctl -u venaris-ftp-provisioner` for errors.

The final device check requires the Willfine camera and a deployed server with a certificate for the configured FTPS host. The local automated tests cover IMEI validation and authenticated password encryption; they cannot emulate the camera's FTPS client or the Hetzner network boundary.

