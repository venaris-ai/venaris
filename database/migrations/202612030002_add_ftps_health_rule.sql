insert into public.camera_health_rules (import_method, stale_after_minutes, offline_after_minutes)
select 'ftps', stale_after_minutes, offline_after_minutes
from public.camera_health_rules
where import_method = 'ftp'
on conflict (import_method) do nothing;

