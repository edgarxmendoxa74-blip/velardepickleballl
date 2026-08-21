/**
 * One-time script to create admin user in Supabase
 * Run with: node scripts/create-admin.js
 */

const fs = require('fs');
const path = require('path');

// Load .env.local
const envPath = path.join(__dirname, '..', '.env.local');
if (fs.existsSync(envPath)) {
  const envContent = fs.readFileSync(envPath, 'utf8');
  envContent.split('\n').forEach(line => {
    const match = line.match(/^([^#=]+)=(.*)$/);
    if (match) {
      const key = match[1].trim();
      const value = match[2].trim();
      if (key && !process.env[key]) {
        process.env[key] = value;
      }
    }
  });
}

const SUPABASE_URL = process.env.NEXT_PUBLIC_SUPABASE_URL;
const SERVICE_KEY = process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_SECRET_KEY;

if (!SUPABASE_URL || !SERVICE_KEY) {
  console.error('❌ Missing required environment variables:');
  console.error('   NEXT_PUBLIC_SUPABASE_URL:', SUPABASE_URL ? '✓' : '✗');
  console.error('   SUPABASE_SERVICE_ROLE_KEY:', SERVICE_KEY ? '✓' : '✗');
  process.exit(1);
}

const ADMIN_EMAIL = 'admin@hassypickleball.com';
const ADMIN_PASSWORD = 'Hassy2024!';
const CLUB_ID = '00000000-0000-4000-8000-000000000001';

async function createAdminUser() {
  console.log('🔧 Creating admin user...\n');

  try {
    // Step 1: Create auth user
    console.log('1️⃣  Creating auth user:', ADMIN_EMAIL);
    const authUser = await fetch(`${SUPABASE_URL}/auth/v1/admin/users`, {
      method: 'POST',
      headers: {
        'apikey': SERVICE_KEY,
        'Authorization': `Bearer ${SERVICE_KEY}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        email: ADMIN_EMAIL,
        password: ADMIN_PASSWORD,
        email_confirm: true,
        user_metadata: {
          full_name: 'Admin User'
        }
      })
    });

    if (!authUser.ok) {
      const error = await authUser.text();
      if (error.includes('already been registered')) {
        console.log('   ℹ️  User already exists, looking up...');
        
        // Get existing user
        const listResponse = await fetch(`${SUPABASE_URL}/auth/v1/admin/users`, {
          headers: {
            'apikey': SERVICE_KEY,
            'Authorization': `Bearer ${SERVICE_KEY}`
          }
        });
        const { users } = await listResponse.json();
        const existingUser = users.find(u => u.email === ADMIN_EMAIL);
        
        if (!existingUser) {
          throw new Error('User exists but could not be found');
        }
        
        var userId = existingUser.id;
        console.log('   ✓ Found existing user:', userId);
      } else {
        throw new Error(`Auth user creation failed: ${error}`);
      }
    } else {
      const userData = await authUser.json();
      var userId = userData.id;
      console.log('   ✓ Auth user created:', userId);
    }

    // Step 2: Create staff record
    console.log('\n2️⃣  Creating staff record...');
    const staffResponse = await fetch(`${SUPABASE_URL}/rest/v1/staff`, {
      method: 'POST',
      headers: {
        'apikey': SERVICE_KEY,
        'Authorization': `Bearer ${SERVICE_KEY}`,
        'Content-Type': 'application/json',
        'Prefer': 'return=representation'
      },
      body: JSON.stringify({
        user_id: userId,
        club_id: CLUB_ID,
        role: 'admin',
        full_name: 'Admin User',
        is_active: true
      })
    });

    if (!staffResponse.ok) {
      const error = await staffResponse.text();
      if (error.includes('duplicate key') || error.includes('already exists')) {
        console.log('   ℹ️  Staff record already exists');
        
        // Update to make sure it's active
        const updateResponse = await fetch(`${SUPABASE_URL}/rest/v1/staff?user_id=eq.${userId}`, {
          method: 'PATCH',
          headers: {
            'apikey': SERVICE_KEY,
            'Authorization': `Bearer ${SERVICE_KEY}`,
            'Content-Type': 'application/json'
          },
          body: JSON.stringify({
            is_active: true,
            role: 'admin'
          })
        });
        
        if (updateResponse.ok) {
          console.log('   ✓ Staff record updated');
        }
      } else {
        throw new Error(`Staff record creation failed: ${error}`);
      }
    } else {
      console.log('   ✓ Staff record created');
    }

    console.log('\n✅ Admin user setup complete!\n');
    console.log('📋 Login credentials:');
    console.log('   Email:', ADMIN_EMAIL);
    console.log('   Password:', ADMIN_PASSWORD);
    console.log('\n🔗 Admin dashboard: http://localhost:3000/admin');
    console.log('🔗 Sign in: http://localhost:3000/staff/sign-in\n');

  } catch (error) {
    console.error('\n❌ Error:', error.message);
    process.exit(1);
  }
}

createAdminUser();
