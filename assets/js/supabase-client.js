import { createClient } from "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.120.0/+esm";

const SUPABASE_URL = "https://lgsvqnnhrvtnfdigqrmz.supabase.co";
const SUPABASE_PUBLISHABLE_KEY = "sb_publishable_QCJGPfuIm7QAWwfU1brU6Q_pZUzIBj9";

export const supabase = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: true
  }
});
