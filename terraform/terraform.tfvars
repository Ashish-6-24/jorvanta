aws_region      = "us-east-1"
cluster_name    = "jorvanta-eks"
cluster_version = "1.36"
admin_cidr      = "192.0.2.1/32" # Replace with "<YOUR_PUBLIC_IP>/32" before deploying

node_capacity_type  = "SPOT" # ~$0.05/hr for 2x t3a.large Spot during <$1 ephemeral 30-min proof runs
node_instance_types = ["t3a.large", "t3.large"]
node_min_count      = 2
node_desired_count  = 2
node_max_count      = 3
node_disk_size      = 30
single_nat_gateway  = true
monthly_budget_usd  = 2
