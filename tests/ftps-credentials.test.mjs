import crypto from "node:crypto";
import test from "node:test";
import assert from "node:assert/strict";
import { encryptFtpsPassword, encryptionKeyFromHex } from "../infrastructure/hetzner-worker/ftps-credentials.mjs";

const testKey = "a".repeat(64);

test("encrypts FTPS passwords as authenticated ciphertext that can be recovered with the server key", () => {
  const password = "camera-secret-123";
  const encrypted = encryptFtpsPassword(password, testKey);
  const [version, ivHex, tagHex, ciphertextHex] = encrypted.split(":");
  assert.equal(version, "v1");
  assert.notEqual(encrypted, password);
  const decipher = crypto.createDecipheriv("aes-256-gcm", encryptionKeyFromHex(testKey), Buffer.from(ivHex, "hex"));
  decipher.setAuthTag(Buffer.from(tagHex, "hex"));
  const clear = Buffer.concat([decipher.update(Buffer.from(ciphertextHex, "hex")), decipher.final()]).toString("utf8");
  assert.equal(clear, password);
});

test("uses a fresh nonce and rejects malformed encryption keys", () => {
  assert.notEqual(encryptFtpsPassword("same", testKey), encryptFtpsPassword("same", testKey));
  assert.throws(() => encryptionKeyFromHex("short"), /64 hexadecimal/);
});

