-- Allow free-shipping coupons in the existing Supabase database.
BEGIN;

ALTER TABLE public.coupons
  DROP CONSTRAINT IF EXISTS coupons_coupon_type_check,
  ADD CONSTRAINT coupons_coupon_type_check
    CHECK (coupon_type IN ('coupon', 'cashback', 'offer', 'extra_discount', 'free_shipping'));

COMMIT;
