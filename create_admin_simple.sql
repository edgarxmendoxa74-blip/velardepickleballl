-- Simple script to add admin@hassypickleball.com to staff table
-- Run this in Supabase Dashboard → SQL Editor
-- Or copy the INSERT statement below

-- First, check if the user exists in auth.users by email
-- You'll need to get the user_id from the Supabase dashboard auth users table

-- Option 1: If you know the user_id already, use this:
-- INSERT INTO public.staff (user_id, club_id, role, full_name, is_active)
-- VALUES (
--   'YOUR_USER_ID_HERE',
--   '00000000-0000-4000-8000-000000000001',
--   'admin',
--   'Admin User',
--   true
-- );

-- Option 2: Create both auth user AND staff record
-- This uses the auth.users table directly (requires admin privileges)

DO $$
DECLARE
    existing_user_id UUID;
    new_user_id UUID;
    club_id UUID := '00000000-0000-4000-8000-000000000001';
BEGIN
    -- Check if user already exists
    SELECT id INTO existing_user_id
    FROM auth.users
    WHERE email = 'admin@hassypickleball.com';
    
    IF existing_user_id IS NOT NULL THEN
        -- User exists, just add/update staff record
        new_user_id := existing_user_id;
        RAISE NOTICE 'Found existing user: %', new_user_id;
        
        -- Try to insert, or update if already exists
        INSERT INTO public.staff (user_id, club_id, role, full_name, is_active)
        VALUES (new_user_id, club_id, 'admin', 'Admin User', true)
        ON CONFLICT (user_id) 
        DO UPDATE SET 
            is_active = true,
            role = 'admin',
            full_name = 'Admin User';
            
        RAISE NOTICE 'Staff record created/updated for user: %', new_user_id;
    ELSE
        -- User doesn't exist - you need to create it first via Supabase Auth
        RAISE EXCEPTION 'User admin@hassypickleball.com not found in auth.users. Please create it first via Supabase Dashboard → Authentication → Add User, then run this script again.';
    END IF;
END $$;
