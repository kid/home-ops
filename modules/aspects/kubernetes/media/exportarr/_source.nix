# exportarr's v3, merged to main but neither released nor published as an
# image: only v3's <app>_queue_total counts the queue per state, which the
# stuck-download alert needs (v2 emits one series, the queue's size, under
# the last item's labels). Both the image and the dashboards come from it.
# Once v3 is released, use upstream's image and drop this pin.
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "onedr0p";
  repo = "exportarr";
  rev = "52bb6eb3b80d2a1bf5f6532567ca7f7da50bdc95";
  hash = "sha256-S1K+igu8C8eLB6mfGZtpJ+BqKEiQRykbYAVD5XkU1x0=";
}
