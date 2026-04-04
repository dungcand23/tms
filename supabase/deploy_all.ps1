param(
  [string]$ProjectRef = "kofdmywlohskjmygrqyg"
)

Write-Host "Linking project $ProjectRef ..."
supabase link --project-ref $ProjectRef

$funcs = @(
  "fb_me",
  "fb_sync",
  "fb_transport_upsert",
  "fb_attach_create",
  "fb_attach_sign_upload",
  "fb_attach_finalize",
  "fb_attach_sign_download",
  "fb_attach_delete"
)

foreach ($f in $funcs) {
  Write-Host "Deploying function $f ..."
  supabase functions deploy $f
}

Write-Host "Done."
