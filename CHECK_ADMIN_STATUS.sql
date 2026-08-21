-- ============================================================================
-- DIAGNOSTIC: Check Admin User Status
-- ============================================================================
-- Run this to see if the admin user exists and is properly configured
-- ============================================================================

-- 1. Check if user exists in auth.users
SELECT 
    id,
    email,
    email_confirmed_at,
    created_at,
    CASE 
        WHEN email_confirmed_at IS NOT NULL THEN '✅ Confirmed'
        ELSE '❌ Not Confirmed'
    END as status
FROM auth.users
WHERE email = 'admin@hassypickleball.com';

-- 2. Check if staff record exists
SELECT 
    s.id,
    s.user_id,
    s.club_id,
    s.role,
    s.full_name,
    s.is_active,
    u.email
FROM staff s
JOIN auth.users u ON u.id = s.user_id
WHERE u.email = 'admin@hassypickleball.com';

-- 3. Check club exists
SELECT id, name, slug FROM clubs WHERE id = '00000000-0000-4000-8000-000000000001';

-- ============================================================================
-- EXPECTED RESULTS:
-- 
-- Query 1 should show: 
--   - User with email admin@hassypickleball.com
--   - Status: ✅ Confirmed
--
-- Query 2 should show:
--   - Staff record with role = 'admin'
--   - is_active = true
--
-- Query 3 should show:
--   - Baseline Pickleball Club
--
-- If any query returns empty, that's the problem!
-- ============================================================================
