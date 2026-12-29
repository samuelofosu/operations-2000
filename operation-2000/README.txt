NILLOC OPERATION 2,000 — COMPLETE APP FOUNDATION

Files:
- index.html / styles.css / app.js: responsive single-page web application.
- config.js: project URL and browser-safe Supabase publishable key.
- supabase-setup.sql: additive weekly-planning schema and RLS policies.
- assets/nilloc-logo.webp: clinic logo.

Included modules:
Overview, outreach tracker CRUD, screening activities CRUD, memberships CRUD,
follow-ups CRUD, contacts CRUD, payments CRUD, weekly plans and plan-item CRUD,
teams list/edit (admin), reports and CSV exports.
Team users are scoped to their team by RLS and application queries. Admin can view all teams.

IMPORTANT IMPLEMENTATION NOTES:
1. Back up your Supabase project before running supabase-setup.sql.
2. Review existing RLS policies before running the script. New policies are named op2000_*.
   PostgreSQL permissive policies combine with OR, so review/remove conflicting old policies
   if they grant broader access than intended.
3. This package expects the exact public table/column names in the supplied schema export.
4. weekly_plans is added because the export has weekly_plan_items.plan_id but no weekly_plans table.
5. Account creation is deliberately not implemented in browser code. Supabase Auth admin user
   creation requires a trusted server-side Edge Function with SUPABASE_SERVICE_ROLE_KEY stored
   as a server secret. Do not paste that key into config.js.
6. Review all RLS policies and test with one admin and one account from each team before go-live.
7. To run locally: open folder in VS Code and use Live Server. Do not open via file://.
8. The original workbook uses these outreach statuses:
   Not Started; Completed - Positive; Completed - Follow-up;
   Completed - Not Interested; Not Reached; Rescheduled.
   The app retains these statuses.
