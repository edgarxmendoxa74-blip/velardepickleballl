/**
 * Temporary admin setup page
 * Visit http://localhost:3000/setup-admin once to create the admin user
 * DELETE THIS FILE after creating the admin
 */

import { redirect } from 'next/navigation'
import { createSupabaseServerClient } from '@/lib/supabase/server'

const ADMIN_EMAIL = 'admin@hassypickleball.com'
const ADMIN_PASSWORD = 'Hassy2024!'
const CLUB_ID = '00000000-0000-4000-8000-000000000001'

export default async function SetupAdminPage() {
  const supabase = await createSupabaseServerClient()

  let message = ''
  let error = ''
  let userId = null

  try {
    // Check if admin already exists
    const { data: existingStaff } = await supabase
      .from('staff')
      .select('user_id, full_name, role, is_active')
      .eq('club_id', CLUB_ID)
      .single()

    if (existingStaff) {
      // Admin already exists, just show the credentials
      message = 'Admin user already exists!'
      userId = existingStaff.user_id
    } else {
      // Try to create the user via auth signup
      const { data: authData, error: signUpError } = await supabase.auth.signUp({
        email: ADMIN_EMAIL,
        password: ADMIN_PASSWORD,
        options: {
          data: {
            full_name: 'Admin User'
          }
        }
      })

      if (signUpError) {
        // Check if user already exists in auth
        if (signUpError.message?.includes('already registered')) {
          // User exists in auth but not in staff table
          // Need to sign in to get the user ID
          const { data: signInData, error: signInError } = await supabase.auth.signInWithPassword({
            email: ADMIN_EMAIL,
            password: ADMIN_PASSWORD
          })

          if (signInError) {
            throw new Error(`Could not sign in existing user: ${signInError.message}`)
          }

          userId = signInData.user?.id
        } else {
          throw signUpError
        }
      } else {
        userId = authData.user?.id
      }

      if (!userId) {
        throw new Error('Could not determine user ID')
      }

      // Create staff record
      const { error: staffError } = await supabase
        .from('staff')
        .insert({
          user_id: userId,
          club_id: CLUB_ID,
          role: 'admin',
          full_name: 'Admin User',
          is_active: true
        })

      if (staffError) {
        if (staffError.message?.includes('duplicate') || staffError.code === '23505') {
          message = 'Admin staff record already exists!'
        } else {
          throw staffError
        }
      } else {
        message = 'Admin user created successfully!'
      }
    }
  } catch (err: any) {
    error = err.message || 'Unknown error occurred'
    console.error('Setup admin error:', err)
  }

  return (
    <div className="min-h-screen bg-gray-50 flex items-center justify-center p-4">
      <div className="max-w-md w-full bg-white rounded-lg shadow-lg p-8">
        <h1 className="text-2xl font-bold text-gray-900 mb-6">
          🔧 Admin Setup
        </h1>

        {message && (
          <div className="mb-6 p-4 bg-green-50 border border-green-200 rounded-lg">
            <p className="text-green-800 font-medium">{message}</p>
          </div>
        )}

        {error && (
          <div className="mb-6 p-4 bg-red-50 border border-red-200 rounded-lg">
            <p className="text-red-800 font-medium">Error: {error}</p>
            <p className="text-red-600 text-sm mt-2">
              You may need to configure the SUPABASE_SERVICE_ROLE_KEY in .env.local
            </p>
          </div>
        )}

        <div className="space-y-4">
          <div>
            <h2 className="text-lg font-semibold text-gray-900 mb-3">
              Admin Credentials
            </h2>
            <div className="bg-gray-50 p-4 rounded-lg space-y-2 font-mono text-sm">
              <div>
                <span className="text-gray-600">Email:</span>{' '}
                <span className="font-semibold">{ADMIN_EMAIL}</span>
              </div>
              <div>
                <span className="text-gray-600">Password:</span>{' '}
                <span className="font-semibold">{ADMIN_PASSWORD}</span>
              </div>
              {userId && (
                <div>
                  <span className="text-gray-600">User ID:</span>{' '}
                  <span className="font-semibold text-xs">{userId}</span>
                </div>
              )}
            </div>
          </div>

          <div className="pt-4 space-y-3">
            <a
              href="/staff/sign-in"
              className="block w-full text-center px-4 py-2 bg-blue-600 text-white font-medium rounded-lg hover:bg-blue-700 transition-colors"
            >
              Go to Sign In
            </a>
            <a
              href="/admin"
              className="block w-full text-center px-4 py-2 bg-gray-200 text-gray-700 font-medium rounded-lg hover:bg-gray-300 transition-colors"
            >
              Go to Admin Dashboard
            </a>
          </div>

          <div className="pt-4 border-t border-gray-200">
            <p className="text-xs text-gray-500">
              ⚠️ <strong>Important:</strong> Delete the file{' '}
              <code className="bg-gray-100 px-1 py-0.5 rounded">
                src/app/setup-admin/page.tsx
              </code>{' '}
              after creating the admin user.
            </p>
          </div>
        </div>
      </div>
    </div>
  )
}
