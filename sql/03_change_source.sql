/* Changes one denied value and one masked value after the first snapshot. Run it while mirroring is on. */
USE mirror_smoke;
UPDATE dbo.customer_restricted SET salary = 9999.99 WHERE customer_id = 1;
UPDATE dbo.customer_masked SET email = N'ana.nova@example.com' WHERE customer_id = 1;
