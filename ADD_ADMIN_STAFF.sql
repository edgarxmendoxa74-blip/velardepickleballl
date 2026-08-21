-- ============================================================================
-- ADD ADMIN STAFF RECORD
-- ============================================================================
-- Run this AFTER creating the user admin@hassypickleball.com in Supabase Dashboard
--
-- Steps:
-- 1. Go to Supabase Dashboard → Authentication → Users
-- 2. Click "Add user" → "Create new user"
-- 3. Enter:
--    Email: admin@hassypickleball.com
--    Password: Hassy2024!
--    ✓ Auto Confirm User (check this box!)
-- 4. Click "Create user"
-- 5. Run this SQL script
-- ============================================================================

-- Option 1: If you know the user already exists, use this helper function
CREATE OR REPLACE FUNCTION add_admin_staff(user_email TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_user_id UUID;
    v_club_id UUID := '00000000-0000-4000-8000-000000000001';
BEGIN
    -- Find the user by email
    SELECT id INTO v_user_id
    FROM auth.users
    WHERE email = user_email;
    
    IF v_user_id IS NULL THEN
        RETURN 'ERROR: User with email ' || user_email || ' not found. Please create the user in Authentication → Users first.';
    END IF;
    
    -- Check if staff record already exists
    IF EXISTS (SELECT 1 FROM staff WHERE user_id = v_user_id) THEN
        -- Update existing record to make sure it's active and admin
        UPDATE staff
        SET is_active = true, role = 'admin', full_name = 'Admin User'
        WHERE user_id = v_user_id;
        
        RETURN '✅ SUCCESS: Staff record updated for user ' || v_user_id::text || '. You can now sign in!';
    ELSE
        -- Insert new staff record
        INSERT INTO staff (user_id, club_id, role, full_name, is_active)
        VALUES (v_user_id, v_club_id, 'admin', 'Admin User', true);
        
        RETURN '✅ SUCCESS: Admin staff record created for user ' || v_user_id::text || '. You can now sign in!';
    END IF;
END;
$$;

-- Run this to create/update the admin staff record:
SELECT add_admin_staff('admin@hassypickleball.com');

-- ============================================================================
-- If successful, you'll see a message like:
-- ✅ SUCCESS: Admin staff record created for user [UUID]. You can now sign in!
--
-- Then go to: http://localhost:3000/staff/sign-in
-- Email: admin@hassypickleball.com
-- Password: Hassy2024!
-- ============================================================================


-- ============================================================================
-- Option 2: Manual approach (if you have the user ID)
-- ============================================================================
-- If you prefer to manually insert (replace YOUR_USER_ID_HERE with actual UUID):

/*
INSERT INTO staff (user_id, club_id, role, full_name, is_active)
VALUES (
    'YOUR_USER_ID_HERE',  -- Replace with the UUID from auth.users table
    '00000000-0000-4000-8000-000000000001',
    'admin',
    'Admin User',
    true
)
ON CONFLICT (user_id) 
DO UPDATE SET 
    is_active = true,
    role = 'admin',
    full_name = 'Admin User';
*/
