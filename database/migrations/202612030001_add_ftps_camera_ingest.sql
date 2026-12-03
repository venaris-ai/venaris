alter table public.camera_ingest_configs
  add column if not exists imei text,
  add column if not exists ftps_password_encrypted text;

alter table public.camera_ingest_configs
  drop constraint if exists camera_ingest_configs_method_check,
  add constraint camera_ingest_configs_method_check
    check (method = any (array['smtp','ftp','ftps','manual']::text[])),
  drop constraint if exists camera_ingest_configs_direction_check,
  add constraint camera_ingest_configs_direction_check check (
    (method = 'smtp' and smtp_alias is not null)
    or (method = 'ftp' and ftp_username is not null)
    or (method = 'ftps' and ftp_username is not null)
    or method = 'manual'
  ),
  add constraint camera_ingest_configs_imei_format_check
    check (imei is null or imei ~ '^[0-9]{15}$');

create unique index if not exists idx_camera_ingest_configs_active_imei
  on public.camera_ingest_configs (imei)
  where is_active = true and imei is not null;

comment on column public.camera_ingest_configs.ftps_password_encrypted is
  'AES-256-GCM encrypted camera FTPS password. Encryption key remains on the Hetzner provisioner; never return this value to clients.';

create or replace function public.create_camera_with_provisioning(
  p_organization_id uuid,
  p_camera_name text,
  p_method text,
  p_revier_id uuid default null,
  p_vendor text default null,
  p_location_name text default null,
  p_brand text default null,
  p_model text default null,
  p_latitude double precision default null,
  p_longitude double precision default null,
  p_direction_deg integer default null,
  p_installed_at timestamp with time zone default null,
  p_notes text default null
) returns table(
  camera_id uuid,
  technical_name text,
  ingest_token text,
  smtp_alias text,
  ftp_username text,
  ftp_inbox_path text,
  manual_label text
)
language plpgsql
set search_path to 'public', 'pg_temp'
as $$
declare
  v_camera_code text;
  v_seq integer;
  v_technical_name text;
  v_camera_id uuid;
  v_ingest_token text;
  v_smtp_alias text;
  v_ftp_username text;
  v_ftp_inbox_path text;
  v_manual_label text;
  v_status text;
  v_revier_org_id uuid;
begin
  select o.camera_code into v_camera_code
  from public.organizations o where o.id = p_organization_id;

  if v_camera_code is null then raise exception 'organization camera_code not found'; end if;

  if p_revier_id is not null then
    select r.organization_id into v_revier_org_id from public.reviers r where r.id = p_revier_id;
    if v_revier_org_id is null then raise exception 'revier not found'; end if;
    if v_revier_org_id <> p_organization_id then raise exception 'revier does not belong to organization'; end if;
  end if;

  v_seq := public.next_camera_sequence(p_organization_id);
  v_technical_name := public.build_camera_technical_name(v_camera_code, v_seq);
  v_ingest_token := encode(extensions.gen_random_bytes(24), 'hex');
  v_smtp_alias := null;
  v_ftp_username := null;
  v_ftp_inbox_path := null;
  v_manual_label := null;

  if p_method = 'smtp' then
    v_smtp_alias := v_technical_name || '@cams.venaris.io';
    v_status := 'pending';
  elsif p_method in ('ftp', 'ftps') then
    v_ftp_username := v_technical_name;
    v_ftp_inbox_path := '/data/ftp-ingest/' || v_technical_name || '/inbox';
    v_status := 'pending';
  elsif p_method = 'manual' then
    v_manual_label := v_technical_name;
    v_status := 'ready';
  else
    raise exception 'invalid method';
  end if;

  insert into public.cameras (
    organization_id, revier_id, name, technical_name, import_method, ingest_token,
    location_name, brand, model, latitude, longitude, direction_deg, is_active,
    installed_at, notes
  ) values (
    p_organization_id, p_revier_id, p_camera_name, v_technical_name, p_method,
    v_ingest_token, p_location_name, p_brand, p_model, p_latitude, p_longitude,
    p_direction_deg, true, p_installed_at, p_notes
  ) returning id into v_camera_id;

  insert into public.camera_ingest_configs (
    camera_id, method, is_active, provisioning_status, smtp_alias, ftp_username,
    ftp_inbox_path, manual_label, ingest_token, vendor
  ) values (
    v_camera_id, p_method, true, v_status, v_smtp_alias, v_ftp_username,
    v_ftp_inbox_path, v_manual_label, v_ingest_token, p_vendor
  );

  camera_id := v_camera_id;
  technical_name := v_technical_name;
  ingest_token := v_ingest_token;
  smtp_alias := v_smtp_alias;
  ftp_username := v_ftp_username;
  ftp_inbox_path := v_ftp_inbox_path;
  manual_label := v_manual_label;
  return next;
end;
$$;

