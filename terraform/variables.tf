variable "aws_region" {
  description = "Region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for resource names and the Project tag"
  type        = string
  default     = "mini"
}

variable "vpc_cidr" {
  description = "Address range of the whole VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Address range of the public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "Address range of the private subnet"
  type        = string
  default     = "10.0.2.0/24"
}
variable "instance_type" {
  description = "Size of the two servers"
  type        = string
  default     = "t3.micro"
}