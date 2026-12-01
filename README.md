# AWS VPC Basics with Terraform

A small AWS network built as code: one VPC with a public and a private subnet, a server in each, and security groups that let only the right traffic through. The design is then tested with real connection attempts, so the difference between "public" and "private" is shown and not just described.

This is the foundation project. The larger [network segmentation project](https://github.com/njambiiankaranja/aws-network-segmentation) builds on the same ideas with three tiers, a network ACL, Flow Logs and endpoints.

---

## The Problem It Solves

Every server on AWS must live inside a network. A common beginner mistake is to put everything in one public network, so a database or an internal service is reachable from the internet just because nobody closed the door.

A VPC lets you design the network yourself. By splitting it into a public subnet for what must face the internet and a private subnet for everything else, an internal server cannot be reached from outside, even if someone makes a mistake with a password.

---

## What It Builds

```text
                    Internet
                       |
                Internet Gateway
                       |
 +---------------------+---------------------------+
 | VPC 10.0.0.0/16                                 |
 |                                                 |
 |  Public subnet 10.0.1.0/24                      |
 |    route table: 0.0.0.0/0 -> internet gateway   |
 |    web server (public IP, port 80 open)         |
 |           |                                     |
 |           |  port 80, allowed by security group |
 |           v                                     |
 |  Private subnet 10.0.2.0/24                     |
 |    route table: local only                      |
 |    private server (no public IP)                |
 +-------------------------------------------------+
```

| Part | What it is |
|---|---|
| VPC | A private network with the address range `10.0.0.0/16` |
| Public subnet | A slice of the VPC, `10.0.1.0/24`, whose route table has a route to the internet gateway |
| Private subnet | A slice of the VPC, `10.0.2.0/24`, whose route table has no route to the internet |
| Internet gateway | The door between the VPC and the internet |
| Route tables | One per subnet. They decide where traffic may go |
| Security groups | Firewalls on the servers. The private server accepts port 80 only from the web server's group |
| Web server | An Amazon Linux 2023 instance in the public subnet, reachable through Session Manager |
| Private server | An instance in the private subnet with no public IP address |

Both servers run a tiny web page, started by a script, so each connection test returns a message that names the server that answered.

---

## How "Public" and "Private" Work

A subnet is public for one reason only: its route table sends `0.0.0.0/0` (all internet traffic) to an internet gateway. There is no setting called "public" on the subnet itself.

| | Public route table | Private route table |
|---|---|---|
| `10.0.0.0/16` to `local` | Yes | Yes |
| `0.0.0.0/0` to internet gateway | Yes | No |

The private subnet has the same `local` route as the public one, so servers inside the VPC can reach each other, but nothing in it has a path to the internet. The private server also has no public IP address, so there is nothing for the internet to connect to.

### Security groups

Security groups decide who may talk to a server, and on which port. They are stateful: if a request is allowed in, the reply is allowed out.

- `mini-web-sg` accepts port 80 from anywhere.
- `mini-private-sg` accepts port 80 only from `mini-web-sg`. It points at the other group, not at an IP address, so the rule keeps working when the web server is replaced.

Routes and security groups are separate layers. The private group allows all outbound traffic, yet the private server still cannot reach the internet, because its route table gives packets no way out.

---

## Design Decisions

| Choice | Why |
|---|---|
| Two subnets in one availability zone | The goal is to show public against private. A real setup would use two zones |
| Security group refers to another group | Rules follow the servers, not their IP addresses |
| No NAT Gateway | It bills every hour, and the lesson here is the difference between a route and no route |
| Session Manager instead of SSH | No port 22 is ever opened, and access is controlled by IAM |
| Shell on the web server only | The private subnet has no path to AWS services, so a shell there would need extra endpoints that cost money |
| IMDSv2 required on both servers | Blocks a common attack that steals instance credentials |
| Start-up script as a Terraform template | Both servers use one script, changed only by the name of their tier |
| Remote Terraform state in S3 | State is not tied to one computer |

---

## Proof: What Can Reach What

The network was deployed and tested. Each result below comes from a real connection attempt.

| Test | From | To | Expected | Result |
|---|---|---|---|---|
| 1 | The internet (browser) | Web server, port 80 | Allowed | Allowed. The page "web server, Hello from the web tier of mini-vpc" loaded |
| 2 | A laptop outside AWS | Private server, `10.0.2.250` | Unreachable | Unreachable. `curl` failed with `Failed to connect to 10.0.2.250 port 80 after 3106 ms: Couldn't connect to server` |
| 3 | Web server (Session Manager shell) | Private server, port 80 | Allowed | Allowed. Returned "private server, Hello from the private tier of mini-vpc" |
| 4 | Web server (Session Manager shell) | `example.com` | Allowed | Allowed. Returned the Example Domain page, because the public subnet has a route to the internet gateway |
| 5 | Route table `mini-private-rt` | Internet | No route | Confirmed. It lists only `10.0.0.0/16 local`. `mini-public-rt` also lists `0.0.0.0/0` to the internet gateway |
| 6 | The private server's network settings | A public address | None | Confirmed. In the EC2 console its Public IPv4 address is empty |

Notes on the results:

- Test 2 failed to connect after about 3 seconds instead of timing out after 5. That is expected for a private address tested from outside AWS: the connection never leaves the home or office network. The stronger evidence that the private server cannot be reached from the internet is tests 5 and 6, which show it has no route to the internet gateway and no public IP.
- The private server's own outbound access was not tested from a shell on it, because no shell was opened there. Its lack of a route is shown by its route table.

---

## Project Structure

```text
aws-vpc-basics/
├── terraform/
│   ├── providers.tf        # Provider version, region and the S3 backend
│   ├── variables.tf        # Inputs and defaults
│   ├── network.tf          # VPC, subnets, internet gateway
│   ├── routes.tf           # Public and private route tables and their associations
│   ├── security.tf         # Web and private security groups
│   ├── iam.tf              # Role and instance profile for Session Manager
│   ├── compute.tf          # AMI lookup and the two servers
│   ├── server.sh.tftpl     # Start-up script for the test web pages
│   └── outputs.tf          # IPs and the web server's instance ID
├── .gitignore
└── README.md
```

Terraform reads every `.tf` file in the folder as one configuration. The split is for people: each file holds one concern, so it is quick to find and easy to review.

### Variables

| Variable | Default | Description |
|---|---|---|
| `aws_region` | `us-east-1` | Region to deploy into |
| `project_name` | `mini` | Prefix for resource names and the `Project` tag |
| `vpc_cidr` | `10.0.0.0/16` | Address range of the whole VPC |
| `public_subnet_cidr` | `10.0.1.0/24` | Address range of the public subnet |
| `private_subnet_cidr` | `10.0.2.0/24` | Address range of the private subnet |
| `instance_type` | `t3.micro` | Size of the two servers |

### Outputs

| Output | Meaning |
|---|---|
| `web_public_ip` | Public address of the web server |
| `web_private_ip` | Private address of the web server |
| `private_server_ip` | Private address of the private server |
| `web_instance_id` | Instance ID, used to open a Session Manager shell |

---

## Deployment

Prerequisites: an AWS account with the AWS CLI configured, Terraform `>= 1.0.0`, and an S3 bucket for remote state (set in `providers.tf`).

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

The apply creates 15 resources. Wait two to three minutes afterwards so the servers can start and register with Session Manager.

### Running the tests

1. **Test 1.** Open `http://<web_public_ip>` in a browser. The web page should load.
2. **Test 2.** From your own computer run `curl -m 5 http://<private_server_ip>`. It should fail to connect.
3. **Tests 3 and 4.** In the AWS console open EC2, select `mini-web`, then Connect, then Session Manager, and run:
   ```bash
   curl -m 5 http://<private_server_ip>
   curl -m 5 http://example.com
   ```
4. **Tests 5 and 6.** In the VPC console compare the Routes tab of `mini-public-rt` and `mini-private-rt`, and check that `mini-private` has no public IPv4 address in the EC2 console.

### Tear down

```bash
terraform destroy
```

---

## Debugging a Connection That Does Not Work

Check the layers in order:

1. **Route.** Does the source subnet have a route to the destination?
2. **Security group.** Does the destination's group allow the source on that port?
3. **The service.** Is anything actually listening on that port?

---

## Things to Know

- **The network is free, the servers are not.** VPCs, subnets, route tables and security groups cost nothing. The two servers bill by the hour while they exist, so destroy the stack when the tests are done.
- **No inbound SSH.** The web server is reached through Session Manager, so no port 22 is ever opened.
- **No shell on the private server.** It has no IAM role and no path to AWS services. To open one you would add VPC endpoints for Session Manager, which cost money while they exist.
- **The private server cannot reach the internet.** It cannot download patches or packages. A real setup would use a NAT gateway or endpoints for that.
- **Plain HTTP.** This project is about the network layout. HTTPS and certificates are a separate layer.
- **One availability zone.** Both subnets share one zone. A production network would span at least two.

---

## Ideas for Extending It

- Add a NAT gateway behind a variable, and watch the private server gain outbound access
- Add Session Manager endpoints so the private server can be tested from its own shell
- Put a second subnet in another availability zone for each tier
- Add a CI workflow that runs `terraform fmt -check` and `terraform validate` on every pull request
- Turn on VPC Flow Logs to see accepted and rejected connections
- Add a network ACL as a second layer, as in the network segmentation project