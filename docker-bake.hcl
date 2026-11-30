# docker buildx bake [base|msvc|ow|ow-linux]
variable "BASE" { default = "target:base" }

group "default" { targets = ["base", "msvc", "ow", "ow-linux"] }

target "base" {
  tags = ["ghcr.io/tpimh/win16-ci:latest"]
}

target "msvc" {
  dockerfile = "Dockerfile.msvc"
  contexts = { "win16-ci" = BASE }
  tags = ["ghcr.io/tpimh/win16-ci:msvc"]
}

target "ow" {
  dockerfile = "Dockerfile.ow"
  contexts = { "win16-ci" = BASE }
  tags = ["ghcr.io/tpimh/win16-ci:ow"]
}

target "ow-linux" {
  dockerfile = "Dockerfile.ow-linux"
  tags = ["ghcr.io/tpimh/win16-ci:ow-linux"]
}
