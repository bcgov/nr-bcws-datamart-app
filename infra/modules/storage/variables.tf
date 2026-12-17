variable "app_name" {
  type = string
}

variable "app_env" {
  type = string
}

variable "location" {
  type = string
}

variable "common_tags" {
  type    = map(string)
  default = {}
}

variable "app_service_subnet" {
  description = "App service subnet ID, needed to allow apps to access storage"
  type = string
}