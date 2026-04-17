# Cloud DNS managed zone for barretta.dev.
# After terraform apply, run: terraform output cloud_dns_nameservers
# Then update GoDaddy to use those 4 nameservers to complete the migration.
#
# IMPORTANT: Before switching nameservers in GoDaddy, add any existing DNS records
# (MX records for email, etc.) as google_dns_record_set resources below.
resource "google_dns_managed_zone" "barretta_dev" {
  name        = "barretta-dev"
  dns_name    = "${var.dns_zone_domain}."
  description = "barretta.dev managed zone"

  depends_on = [google_project_service.apis]
}

resource "google_dns_record_set" "mealie_cname" {
  name         = "${var.domain}."
  type         = "CNAME"
  ttl          = 300
  managed_zone = google_dns_managed_zone.barretta_dev.name
  rrdatas      = ["ghs.googlehosted.com."]
}

# ── Add existing GoDaddy records here before switching nameservers ─────────────
#
# Example MX records for Google Workspace email (uncomment and adjust if needed):
#
# resource "google_dns_record_set" "mx" {
#   name         = "${var.dns_zone_domain}."
#   type         = "MX"
#   ttl          = 3600
#   managed_zone = google_dns_managed_zone.barretta_dev.name
#   rrdatas = [
#     "1 aspmx.l.google.com.",
#     "5 alt1.aspmx.l.google.com.",
#     "5 alt2.aspmx.l.google.com.",
#     "10 alt3.aspmx.l.google.com.",
#     "10 alt4.aspmx.l.google.com.",
#   ]
# }
#
# resource "google_dns_record_set" "txt_spf" {
#   name         = "${var.dns_zone_domain}."
#   type         = "TXT"
#   ttl          = 3600
#   managed_zone = google_dns_managed_zone.barretta_dev.name
#   rrdatas      = ["\"v=spf1 include:_spf.google.com ~all\""]
# }
