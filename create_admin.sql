-- Create admin staff account for Baseline Pickleball Club
-- Email: admin@hassypickleball.com
-- Password: Hassy2024!

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

DO $$
DECLARE
    new_user_id UUID := gen_random_uuid();
    club_id UUID := '00000000-0000-4000-8000-000000000001';
    hashed_pw TEXT := crypt('admin123', gen_salt('bf'));
BEGIN
    -- 1. Insert into auth.users (with empty string tokens instead of NULLs to satisfy GoTrue schema scanner)
    INSERT INTO auth.users (
        id,
        instance_id,
        aud,
        role,
        email,
        encrypted_password,
        email_confirmed_at,
        raw_app_meta_data,
        raw_user_meta_data,
        created_at,
        updated_at,
        confirmation_token,
        recovery_token,
        email_change_token_new,
        email_change,
        phone_change,
        phone_change_token_new,
        reauthentication_token
    ) VALUES (
        new_user_id,
        '00000000-0000-0000-0000-000000000000',
        'authenticated',
        'authenticated',
        'admin@hassypickleball.com',
        hashed_pw,
        NOW(),
        '{"provider":"email","providers":["email"]}',
        '{"full_name": "Admin User"}',
        NOW(),
        NOW(),
        '',
        '',
        '',
        '',
        '',
        '',
        ''
    );

    -- 2. Insert into auth.identities
    INSERT INTO auth.identities (
        id,
        user_id,
        identity_data,
        provider,
        provider_id,
        last_sign_in_at,
        created_at,
        updated_at
    ) VALUES (
        gen_random_uuid(),
        new_user_id,
        format('{"sub":"%s","email":"%s"}', new_user_id::text, 'admin@hassypickleball.com')::jsonb,
        'email',
        new_user_id::text,
        NOW(),
        NOW(),
        NOW()
    );

    -- 3. Insert into public.staff
    INSERT INTO public.staff (
        user_id,
        club_id,
        role,
        full_name,
        is_active
    ) VALUES (
        new_user_id,
        club_id,
        'admin',
        'Admin User',
        true
    );
END $$;
