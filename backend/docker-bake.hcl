variable "TAG" {
  default = "dev"
}

variable "REGISTRY" {
  default = "docker.io"
}

variable "IMAGE_NAME" {
  default = "__DOCKERHUB_USER__/jorvanta-backend"
}

variable "SOURCE_URL" {
  default = "https://github.com/Ashish-6-24/jorvanta"
}

group "default" {
  targets = ["backend"]
}

target "backend" {
  context    = "."
  dockerfile = "Dockerfile"
  platforms  = ["linux/amd64", "linux/arm64"]
  tags       = ["${REGISTRY}/${IMAGE_NAME}:${TAG}"]
  labels = {
    "org.opencontainers.image.title"       = "jorvanta-backend"
    "org.opencontainers.image.description" = "JORVANTA Spring Boot banking backend"
    "org.opencontainers.image.source"      = "${SOURCE_URL}"
  }
  attest = [
    "type=provenance,mode=max",
    "type=sbom",
  ]
}
