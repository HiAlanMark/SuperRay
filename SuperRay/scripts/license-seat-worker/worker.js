/**
 * SuperRay — StoreKit 2 JWS Device-Seat Limit Worker (Cloudflare Workers + KV)
 *
 * Cryptographically verifies Apple's StoreKit 2 AppTransaction JWS:
 * 1. Verifies the full X.509 `x5c` certificate chain (`leaf -> intermediate -> root`) and pins
 *    the root certificate's SubjectPublicKeyInfo SHA-256 fingerprint to Apple Root CA - G3
 *    (preventing forged self-signed ES256 JWS attacks!).
 * 2. Verifies the JWS ES256 signature with the verified leaf certificate's P-256 public key.
 * 3. Rejects refunded / revoked receipts (`revocationDate`) and mismatched Bundle IDs.
 * 4. Limits each unique Apple `appTransactionID` purchase to MAX_DEVICES_PER_PURCHASE = 10
 *    active hardware devices (`IOPlatformUUID` / `identifierForVendor` SHA-256 fingerprint),
 *    automatically expiring devices inactive for > 30 days.
 */

const EXPECTED_BUNDLE_ID = "com.superray.app";
const MAX_DEVICES_PER_PURCHASE = 10;
const SEAT_TTL_MS = 30 * 24 * 3600 * 1000; // 30 days rolling window

// Official Apple Root CA - G3 P-384 SubjectPublicKeyInfo SHA-256 hex digest
// (Cer SHA-256: 63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179)
const APPLE_ROOT_CA_G3_CERT_SHA256 =
  "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== "POST" || url.pathname !== "/api/v1/license/heartbeat") {
      return jsonResponse({ allowed: false, code: "not_found" }, 404);
    }

    let body;
    try {
      body = await request.json();
    } catch {
      return jsonResponse({ allowed: false, code: "bad_json" }, 400);
    }

    const { bundleID, deviceFingerprint, jwsTransaction } = body || {};
    if (
      bundleID !== EXPECTED_BUNDLE_ID ||
      typeof deviceFingerprint !== "string" ||
      deviceFingerprint.length < 32 ||
      typeof jwsTransaction !== "string"
    ) {
      return jsonResponse({ allowed: false, code: "invalid_params" }, 400);
    }

    // 1. Cryptographically verify Apple Root CA - G3 certificate chain & JWS ES256 signature
    let verifiedPayload;
    try {
      verifiedPayload = await verifyAppleStoreKitJWS(jwsTransaction);
    } catch (err) {
      return jsonResponse({ allowed: false, code: "invalid_jws", message: String(err) }, 403);
    }

    if (verifiedPayload.bundleId !== EXPECTED_BUNDLE_ID && verifiedPayload.bundleID !== EXPECTED_BUNDLE_ID) {
      return jsonResponse({ allowed: false, code: "bundle_mismatch" }, 403);
    }

    if (verifiedPayload.revocationDate) {
      return jsonResponse({ allowed: false, code: "purchase_revoked" }, 403);
    }

    const txID = String(
      verifiedPayload.appTransactionId ||
      verifiedPayload.originalTransactionId ||
      ""
    );
    if (!txID) {
      return jsonResponse({ allowed: false, code: "missing_tx_id" }, 403);
    }

    // 2. Load & prune rolling 10-device seat map for this purchase ID from KV (`env.LICENSE_SEATS`)
    const kvKey = `purchase:${txID}`;
    const now = Date.now();
    let record = (await env.LICENSE_SEATS.get(kvKey, "json")) || { devices: {} };

    for (const [hw, lastSeen] of Object.entries(record.devices)) {
      if (now - Number(lastSeen) > SEAT_TTL_MS) {
        delete record.devices[hw];
      }
    }

    const activeList = Object.keys(record.devices);
    const alreadyBound = Object.prototype.hasOwnProperty.call(record.devices, deviceFingerprint);

    if (!alreadyBound && activeList.length >= MAX_DEVICES_PER_PURCHASE) {
      return jsonResponse(
        {
          allowed: false,
          code: "seat_limit_exceeded",
          activeDevices: activeList.length,
          maxDevices: MAX_DEVICES_PER_PURCHASE,
        },
        403
      );
    }

    // 3. Register / refresh this hardware device's rolling seat timestamp
    record.devices[deviceFingerprint] = now;
    await env.LICENSE_SEATS.put(kvKey, JSON.stringify(record), {
      expirationTtl: 60 * 24 * 3600,
    });

    return jsonResponse(
      {
        allowed: true,
        activeDevices: Object.keys(record.devices).length,
        maxDevices: MAX_DEVICES_PER_PURCHASE,
      },
      200
    );
  },
};

async function verifyAppleStoreKitJWS(jws) {
  const parts = jws.split(".");
  if (parts.length !== 3) throw new Error("Malformed JWS");

  const header = JSON.parse(base64UrlDecodeToString(parts[0]));
  if (header.alg !== "ES256" || !Array.isArray(header.x5c) || header.x5c.length < 3) {
    throw new Error("Unsupported or incomplete x5c JWS header");
  }

  const certDers = header.x5c.map((b64) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));

  // 1. Pin root certificate (`x5c[x5c.length - 1]`) strictly to Apple Root CA - G3 SHA-256
  const rootDer = certDers[certDers.length - 1];
  const rootHashBuf = await crypto.subtle.digest("SHA-256", rootDer);
  const rootHashHex = Array.from(new Uint8Array(rootHashBuf))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
  if (rootHashHex !== APPLE_ROOT_CA_G3_CERT_SHA256) {
    throw new Error("Root certificate is not Apple Root CA - G3");
  }

  // 2. Verify each parent -> child X.509 ECDSA signature down the chain (`root -> intermediate -> leaf`)
  for (let i = certDers.length - 1; i > 0; i--) {
    await verifyX509ChildSignedByIssuer(certDers[i - 1], certDers[i]);
  }

  // 3. Verify JWS payload signature using verified leaf P-256 public key (`certDers[0]`)
  const leafSpki = extractEcSpkiFromCertDer(certDers[0]);
  const leafKey = await crypto.subtle.importKey(
    "spki",
    leafSpki.spki,
    { name: "ECDSA", namedCurve: leafSpki.curve },
    false,
    ["verify"]
  );

  const signingInput = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
  const signature = base64UrlDecodeToBytes(parts[2]);
  const valid = await crypto.subtle.verify(
    { name: "ECDSA", hash: "SHA-256" },
    leafKey,
    signature,
    signingInput
  );
  if (!valid) throw new Error("JWS ECDSA signature invalid");

  return JSON.parse(base64UrlDecodeToString(parts[1]));
}

async function verifyX509ChildSignedByIssuer(childDer, issuerDer) {
  const issuerInfo = extractEcSpkiFromCertDer(issuerDer);
  const issuerKey = await crypto.subtle.importKey(
    "spki",
    issuerInfo.spki,
    { name: "ECDSA", namedCurve: issuerInfo.curve },
    false,
    ["verify"]
  );
  const { tbsBytes, rawEcdsaSig } = parseX509TbsAndEcdsaSig(childDer, issuerInfo.coordLen);
  const ok = await crypto.subtle.verify(
    { name: "ECDSA", hash: issuerInfo.hash },
    issuerKey,
    rawEcdsaSig,
    tbsBytes
  );
  if (!ok) throw new Error("X.509 certificate chain signature mismatch");
}

function extractEcSpkiFromCertDer(der) {
  // P-256 SPKI prefix (91 bytes total)
  const p256Prefix = [
    0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01,
    0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00,
  ];
  // P-384 SPKI prefix (120 bytes total = 0x76 + 2)
  const p384Prefix = [
    0x30, 0x76, 0x30, 0x10, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01,
    0x06, 0x05, 0x2b, 0x81, 0x04, 0x00, 0x22, 0x03, 0x62, 0x00,
  ];
  const p256Idx = findBytes(der, p256Prefix);
  if (p256Idx >= 0) {
    return {
      spki: der.slice(p256Idx, p256Idx + 91).buffer,
      curve: "P-256",
      hash: "SHA-256",
      coordLen: 32,
    };
  }
  const p384Idx = findBytes(der, p384Prefix);
  if (p384Idx >= 0) {
    return {
      spki: der.slice(p384Idx, p384Idx + 120).buffer,
      curve: "P-384",
      hash: "SHA-384",
      coordLen: 48,
    };
  }
  throw new Error("Unsupported EC SubjectPublicKeyInfo in certificate");
}

function parseX509TbsAndEcdsaSig(der, coordLen) {
  let pos = 0;
  const outer = readDerTlv(der, pos);
  pos = outer.contentOffset;
  const tbs = readDerTlv(der, pos);
  const tbsBytes = der.slice(tbs.startOffset, tbs.nextOffset);
  const sigAlg = readDerTlv(der, tbs.nextOffset);
  const sigBitStr = readDerTlv(der, sigAlg.nextOffset);
  // Skip leading unused-bits byte (0x00) of BIT STRING
  const asn1Sig = der.slice(sigBitStr.contentOffset + 1, sigBitStr.nextOffset);
  const rawEcdsaSig = asn1DerEcdsaToP1363(asn1Sig, coordLen);
  return { tbsBytes, rawEcdsaSig };
}

function asn1DerEcdsaToP1363(asn1Sig, coordLen) {
  const seq = readDerTlv(asn1Sig, 0);
  const rTlv = readDerTlv(asn1Sig, seq.contentOffset);
  const sTlv = readDerTlv(asn1Sig, rTlv.nextOffset);
  const out = new Uint8Array(coordLen * 2);
  copyBigIntFixed(asn1Sig.slice(rTlv.contentOffset, rTlv.nextOffset), out, 0, coordLen);
  copyBigIntFixed(asn1Sig.slice(sTlv.contentOffset, sTlv.nextOffset), out, coordLen, coordLen);
  return out;
}

function copyBigIntFixed(src, dst, dstOffset, width) {
  let start = 0;
  while (start < src.length - 1 && src[start] === 0x00) start++;
  const trimmed = src.slice(start);
  if (trimmed.length > width) throw new Error("ECDSA coordinate overflow");
  dst.set(trimmed, dstOffset + (width - trimmed.length));
}

function readDerTlv(buf, offset) {
  const tag = buf[offset];
  let p = offset + 1;
  let len = buf[p++];
  if (len & 0x80) {
    const nBytes = len & 0x7f;
    len = 0;
    for (let i = 0; i < nBytes; i++) len = (len << 8) | buf[p++];
  }
  return { tag, startOffset: offset, contentOffset: p, length: len, nextOffset: p + len };
}

function findBytes(haystack, needle) {
  outer: for (let i = 0; i <= haystack.length - needle.length; i++) {
    for (let j = 0; j < needle.length; j++) {
      if (haystack[i + j] !== needle[j]) continue outer;
    }
    return i;
  }
  return -1;
}

function base64UrlDecodeToBytes(b64url) {
  const pad = "=".repeat((4 - (b64url.length % 4)) % 4);
  const b64 = (b64url + pad).replace(/-/g, "+").replace(/_/g, "/");
  return Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
}

function base64UrlDecodeToString(b64url) {
  return new TextDecoder().decode(base64UrlDecodeToBytes(b64url));
}

function jsonResponse(obj, status = 200) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}
