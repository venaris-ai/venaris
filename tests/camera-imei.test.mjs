import test from "node:test";
import assert from "node:assert/strict";
import { normalizeCameraImei } from "../src/lib/cameraImei.mjs";

test("accepts and trims exactly 15 numeric IMEI digits", () => {
  assert.equal(normalizeCameraImei(" 123456789012345 "), "123456789012345");
});

test("rejects short, long, and non-numeric IMEIs", () => {
  assert.equal(normalizeCameraImei("12345678901234"), null);
  assert.equal(normalizeCameraImei("1234567890123456"), null);
  assert.equal(normalizeCameraImei("12345678901234x"), null);
});

test("treats a missing IMEI as optional", () => {
  assert.equal(normalizeCameraImei(null), null);
  assert.equal(normalizeCameraImei(""), null);
});

