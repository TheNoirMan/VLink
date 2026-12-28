import test from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { validatePaymentVerification } from 'razorpay/dist/utils/razorpay-utils.js';

function computeHmacSha256Hex(secret, payload) {
  return crypto.createHmac('sha256', secret).update(payload).digest('hex');
}

function timingSafeEqualStr(a, b) {
  const ab = Buffer.from(a, 'utf8');
  const bb = Buffer.from(b, 'utf8');
  if (ab.length !== bb.length) return false;
  return crypto.timingSafeEqual(ab, bb);
}

test('Razorpay HMAC-SHA256 payment signature matches official SDK verification', () => {
  const secret = 'test_secret_123456';
  const orderId = 'order_Pxyz1234567890';
  const paymentId = 'pay_Abcd1234567890';
  const signature = computeHmacSha256Hex(secret, `${orderId}|${paymentId}`);

  assert.equal(
    validatePaymentVerification(
      { order_id: orderId, payment_id: paymentId },
      signature,
      secret,
    ),
    true,
  );
  assert.equal(timingSafeEqualStr(signature, signature), true);
  assert.equal(timingSafeEqualStr(signature, '0'.repeat(signature.length)), false);
  assert.equal(
    validatePaymentVerification(
      { order_id: orderId, payment_id: paymentId },
      '0'.repeat(signature.length),
      secret,
    ),
    false,
  );
});
