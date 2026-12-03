import crypto from "node:crypto";

export function encryptionKeyFromHex(value) {
  const hex = String(value || "").trim();
  if (!/^[a-f0-9]{64}$/i.test(hex)) {
    throw new Error("FTPS_CREDENTIAL_ENCRYPTION_KEY must be 64 hexadecimal characters");
  }
  return Buffer.from(hex, "hex");
}

export function encryptFtpsPassword(password, keyHex) {
  const key = encryptionKeyFromHex(keyHex);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv("aes-256-gcm", key, iv);
  const ciphertext = Buffer.concat([cipher.update(String(password), "utf8"), cipher.final()]);
  return `v1:${iv.toString("hex")}:${cipher.getAuthTag().toString("hex")}:${ciphertext.toString("hex")}`;
}

