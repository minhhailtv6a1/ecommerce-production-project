# AWS Architecture for project

### VPC

- One VPC only
- 6 subnet:
  - public-a
  - public-b
  - app-private-a
  - app-private-b
  - db-private-a
  - db-private-b

- One Internet Gateway:
  - Subnet Association: public-a, public-b

- One NAT Gateway: (in public-a)
  - Subnet Association: app-private-a, app-private-b

- Route Tables:
  - public-rt: public-a, public-b
  - To: Internet Gateway

  - private-rt: private-a, private-b
  - To: NAT Gateway

- Security Groups:
  - ALB Security Group (In: Anywhere HTTP & HTTPS)
  - Frontend Security Group (In: ALB port 3000)
  - Backend Security Group (In: ALB port 8000, Out: RDS port 5432)
  - RDS Security Group (In: Backend port 5432, Out: Anywhere)

### RDS

- Create an instance using PostgresSQL

### ECR

- Create two repositories, one for frontend, one for backend, name of the repositories will be specified in the variables file.

### ECS

- Two task definition, one for frontend, one for backend
- One Cluster only for the whole project

### S3

- Create a S3 bucket for the project (raw file saving purpose)
