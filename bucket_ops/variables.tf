variable "github_username" {
  type = string
}

variable "github_renovate_token" {
  type = string
}

variable "github_runner_token" {
  type = string
}

variable "github_mcp_token" {
  type = string
}

variable "github_woodpecker_oidc_client_id" {
  type = string
}

variable "github_woodpecker_oidc_client_secret" {
  type = string
}

variable "smtp_host" {
  type = string
}

variable "smtp_port" {
  type    = number
  default = 587
}

variable "smtp_username" {
  type = string
}

variable "smtp_password" {
  type = string
}

/*
variable "scrape_proxy_server" {
  type = string
}

variable "scrape_proxy_username" {
  type = string
}

variable "scrape_proxy_password" {
  type = string
}
*/

variable "slack_bot_token" {
  type = string
}

variable "slack_app_token" {
  type = string
}

variable "slack_allowed_users" {
  type = string
}

variable "slack_home_channel" {
  type = string
}

variable "slack_alert_webhook" {
  type = string
}

variable "alpaca_api_key" {
  type = string
}

variable "alpaca_secret_key" {
  type = string
}

variable "gemini_api_key" {
  type = string
}