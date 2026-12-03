drop index if exists public.idx_camera_ingest_configs_active_imei;

create unique index idx_camera_ingest_configs_active_imei
  on public.camera_ingest_configs (coalesce(imei, external_key))
  where is_active = true and (imei is not null or external_key is not null);

