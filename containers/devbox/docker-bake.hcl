variable "REGISTRY" {
  default = "ghcr.io/mrpondi"
}

variable "TAGS" {
  default = "local"
}

variable "REVISION" {
  default = ""
}

variable "SOURCE" {
  default = ""
}

function "tags" {
  params = [image]
  result = [for tag in split(",", TAGS) : "${REGISTRY}/${image}:${tag}"]
}

function "labels" {
  params = [description]
  result = {
    "org.opencontainers.image.description" = description
    "org.opencontainers.image.revision"    = REVISION
    "org.opencontainers.image.source"      = SOURCE
  }
}

group "default" {
  targets = ["devbox"]
}

target "devbox" {
  context   = "."
  labels    = labels("Dev box: T3 Code + agent CLIs + Docker CLI + mise/Homebrew + sshd")
  platforms = ["linux/amd64"]
  tags      = tags("devbox")
}
