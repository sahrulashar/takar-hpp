-- Pro manual (dari admin) dipisah dari Pro Google Play, supaya refund/pembatalan di
-- Google Play bisa mencabut Pro tanpa ikut menghapus Pro yang diberikan admin.
-- `usaha.pro_sampai` tetap jadi acuan "Pro aktif" dan dihitung ulang dari:
--   GREATEST(pro_manual_sampai, langganan Play yang masih aktif).

ALTER TABLE usaha ADD COLUMN pro_manual_sampai DATETIME NULL;

-- Pro yang sudah ada tapi tidak tertutup langganan Play dianggap pemberian manual.
UPDATE usaha u
SET u.pro_manual_sampai = u.pro_sampai
WHERE u.pro_sampai IS NOT NULL
  AND u.pro_sampai > COALESCE(
      (SELECT MAX(l.berlaku_sampai) FROM langganan l WHERE l.usaha_id = u.id),
      CAST('1000-01-01 00:00:00' AS DATETIME));
