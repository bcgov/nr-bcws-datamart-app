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

variable "frontdoor_resource_id" {
  type = string
  description = "Used to allow frontdoor resource access to storage via private link"
}