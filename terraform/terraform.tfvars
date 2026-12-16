aws_region      = "us-east-1"
cluster_name    = "jorvanta-eks"
cluster_version = "1.36"
admin_cidr      = "52.65.170.169/32" # EC2 public IP; update if the instance is stopped/started

node_capacity_type  = "SPOT" # ~$0.07/hr for 3x t3a.large Spot during <$1 ephemeral proof runs
node_instance_types = ["t3a.large", "t3.large"]
node_min_count      = 3
node_desired_count  = 3
node_max_count      = 3
node_disk_size      = 30
single_nat_gateway  = true
alert_email         = "216816636+Ashish-6-24@users.noreply.github.com"
monthly_budget_usd  = 1
