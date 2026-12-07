import os
import sys
import argparse

# cluster-eks is always AWS-native regardless of --provider, since the
# component name itself already commits to EKS.
AWS_ONLY_COMPONENTS = {"cluster-eks"}

class Args:
    args = None
    subcommand = False

    def __init__(self, parent_parser = None):
        if parent_parser:
            self.subcommand = True
            self.parser = parent_parser.add_parser("generate-backend", help="Generate Terraform backend configuration")
        else:
            self.parser = argparse.ArgumentParser(description="Backend generator for Terraform")

        self.parser.add_argument("component", help="Component to generate backend for", choices=["cluster", "cluster-eks", "ops", "platform", "challenges"])
        self.parser.add_argument("bucket", help="S3 bucket name for Terraform state storage")
        self.parser.add_argument("region", help="Region for S3 bucket")
        self.parser.add_argument("endpoint", nargs="?", default=None, help="Endpoint URL for S3-compatible storage (omit for native AWS)")
        self.parser.add_argument("--provider", choices=["hetzner", "aws"], default="hetzner", help="Backend storage provider (default: hetzner)")

    def parse(self):
        if self.subcommand:
            self.args = self.parser.parse_args(sys.argv[2:])
        else:
            self.args = self.parser.parse_args()

    def __getattr__(self, name):
        return getattr(self.args, name)

class Template:
    component = None
    bucket = None
    region = None
    endpoint = None
    provider = None

    def __init__(self, component, bucket, region, endpoint=None, provider="hetzner"):
        self.component = component
        self.bucket = bucket
        self.region = region
        self.endpoint = endpoint
        self.provider = provider

    def is_aws(self):
        return self.provider == "aws" or self.component in AWS_ONLY_COMPONENTS

    def replace(self, template_str, replacements):
        for key, value in replacements.items():
            template_str = template_str.replace(f"%%{key}%%", value)
        return template_str

    def get_template_path(self):
        base_dir = os.path.dirname(os.path.abspath(__file__))
        filename = "backend-aws.hcl" if self.is_aws() else "backend.hcl"
        return os.path.join(base_dir, filename)

    def get_target_path(self):
        base_dir = os.path.dirname(os.path.abspath(__file__))
        target_dir = os.path.join(base_dir, "generated")
        if not os.path.exists(target_dir):
            os.makedirs(target_dir)
        return os.path.join(target_dir, f"{self.component}.hcl")

    def get_template(self):
        template_path = self.get_template_path()
        with open(template_path, "r") as f:
            return f.read()

    def template(self) -> str:
        if not self.is_aws() and self.endpoint is None:
            print("Error: endpoint is required for non-AWS components")
            exit(1)

        replacements = {
            "COMPONENT": self.component,
            "KEY": f"{self.component}.tfstate",
            "S3_BUCKET": self.bucket,
            "S3_REGION": self.region,
        }
        if not self.is_aws():
            replacements["S3_ENDPOINT"] = self.endpoint

        return self.replace(self.get_template(), replacements)

    def run(self):
        backend = self.template()
        target_path = self.get_target_path()
        with open(target_path, "w") as f:
            f.write(backend)
        print(f"Generated backend file at: {target_path}")


class Generator:
    args = None

    def __init__(self, subparser = None):
        if not subparser:
            self.subparser = argparse.ArgumentParser(description="Backend generator for Terraform")
            self.subparser.set_defaults(func=self.run)
            return

        self.subparser = subparser.add_parser("generate-backend", help="Generate Terraform backend configuration", description="Generate Terraform backend configuration for specified component")
        self.subparser.set_defaults(func=self.run)

    def register_subcommand(self):
        self.subparser.add_argument("component", help="Component to generate backend for", choices=["cluster", "cluster-eks", "ops", "platform", "challenges"])
        self.subparser.add_argument("bucket", help="S3 bucket name for Terraform state storage")
        self.subparser.add_argument("region", help="Region for S3 bucket")
        self.subparser.add_argument("endpoint", nargs="?", default=None, help="Endpoint URL for S3-compatible storage (omit for native AWS)")
        self.subparser.add_argument("--provider", choices=["hetzner", "aws"], default="hetzner", help="Backend storage provider (default: hetzner)")

    def run(self, args):
        template = Template(
            component=args.component,
            bucket=args.bucket,
            region=args.region,
            endpoint=args.endpoint,
            provider=getattr(args, "provider", "hetzner"),
        )
        template.run()

if __name__ == "__main__":
    args = Args()
    if args.parser is None:
        print("Failed to initialize argument parser")
        exit(1)

    generator = Generator()
    generator.register_subcommand()

    namespace = args.parser.parse_args()

    generator.run(namespace)
