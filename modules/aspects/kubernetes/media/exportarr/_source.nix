# exportarr v3, unreleased: only v3 counts the queue per state, which the
# stuck-download alert needs.
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "onedr0p";
  repo = "exportarr";
  rev = "52bb6eb3b80d2a1bf5f6532567ca7f7da50bdc95";
  hash = "sha256-S1K+igu8C8eLB6mfGZtpJ+BqKEiQRykbYAVD5XkU1x0=";
}
