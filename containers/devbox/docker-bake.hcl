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
  targets = ["devbox", "paseo", "t3code"]
}

target "devbox" {
  context   = "."
  labels    = labels("Dev box base: agent CLIs + Docker CLI + mise/Homebrew + sshd")
  platforms = ["linux/amd64"]
  tags      = tags("devbox")
}

target "paseo" {
  context   = "harnesses/paseo"
  contexts  = { devbox = "target:devbox" }
  labels    = labels("Dev box Paseo harness: devbox base + Paseo daemon")
  platforms = ["linux/amd64"]
  tags      = tags("devbox-paseo")
}

target "t3code" {
  context   = "harnesses/t3code"
  contexts  = { devbox = "target:devbox" }
  labels    = labels("Dev box T3 Code harness: devbox base + t3 server")
  platforms = ["linux/amd64"]
  tags      = tags("devbox-t3code")
}
