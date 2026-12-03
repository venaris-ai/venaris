export function normalizeCameraImei(value) {
  if (value == null || value === "") return null;
  const normalized = String(value).trim();
  return /^\d{15}$/.test(normalized) ? normalized : null;
}

