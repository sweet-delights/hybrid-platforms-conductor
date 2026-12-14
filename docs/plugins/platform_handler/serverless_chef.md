# PlatformHandler plugin: `serverless_chef`

The `serverless_chef` platform handler is supporting a [Chef repository](https://docs.chef.io/chef_repo/), and deploying services from this repository with using a Chef Infra Server. It uses a client-only deployment process.

The Chef repository concepts supported by this plugin are:
* nodes,
* policies,
* data bags,
* cookbooks,
* knife configuration,
* node attributes,
* policy attributes.

The Chef repository concepts not supported by this plugin are:
* roles,
* environments.

## Requirements

The platform repository has to contain a file named `chef_versions.yml` that will define the required Chef components' versions fro this Chef repository.

Here is the structure of this Yaml file:
* **`workstation`** (*String*): Version of the [Chef Workstation](https://downloads.chef.io/tools/workstation) to be installed locally during the [setup](/docs/executables/setup.md) phase.
* **`client`** (*String*): Version of the [Chef Infra Client](https://docs.chef.io/chef_client_overview/) to be installed on nodes that will be deployed.

Versions can be of the form `major.minor.patch` or only `major.minor` to benefit automatically from latest patch versions.

Chef Workstation executables (`chef`, `chef-client`) are taken from the `PATH` when available, so that this plugin works whatever the Chef Workstation installation directory is.
If they are not available from the `PATH`, the default Chef Workstation installation directory (`/opt/chef-workstation/bin`) is used instead.
During the [setup](/docs/executables/setup.md) phase, Chef Workstation is installed only when it is not installed yet or when its installed version cannot be read.
If another version is installed, setup logs a warning and goes on.

Example of `chef_versions.yml`:
```yaml
---
workstation: '21.5'
client: '17.0'
```

## Chef download license

Chef packages are downloaded from Chef download APIs, which require a license ID: unauthenticated downloads of Chef Infra Client <= 18 have been removed.
The license ID is declared per platform in the `hpc_config.rb` file using the `chef_download_license` DSL method, with a block returning the license ID.
That block is called lazily, only when a Chef download is actually needed, so it can query a secrets store (like the Safe) without impacting commands that do not install Chef.

```ruby
serverless_chef_platform(
  name: 'my-chef',
  path: '/path/to/chef-repo'
)

# The block is called lazily when a Chef package has to be downloaded.
chef_download_license('my-chef') do
  # Read the license ID from your secrets store here.
  'my-license-id'
end
```

The `download_api` option selects the Chef download API:

* **`:commercial`** (*default*): for Free Tier and paid license IDs (`https://chefdownload-commercial.chef.io`).
* **`:community`**: for community persona license IDs (`https://chefdownload-community.chef.io`).
* **`:trial`**: for license IDs starting with `trial-` (`https://chefdownload-trial.chef.io`). The Trial API only supports the latest version.

When `download_api` is not specified, `:trial` is used for license IDs starting with `trial-`, and `:commercial` otherwise.
Free Tier license IDs (starting with `free-`) are used with the commercial API: the community API rejects them with an HTTP 400 'version is not supported on the selected persona or channel' error.

The license ID can also be provided through the `CHEF_LICENSE_ID` environment variable when no license has been configured for the platform.
If no license is configured at all, the plugin falls back to the legacy unauthenticated install script URL and logs a warning: this still works for nodes having Chef already installed, but installing Chef on new nodes fails with an HTTP 402 error.

## Inventory

Inventory is read directly from the `nodes/*.json` files that are present in a Chef repository.

Nodes are expected to use [policies](https://docs.chef.io/policy/) to know which service is to be deployed on a node.

Metadata is taken from the normal attributes defined in the node's json file.

Example of node json:
```json
{
  "name": "test-node",
  "normal": {
    "description": "Single test node",
    "image": "debian_9",
    "private_ips": ["172.16.0.1"],
    "metadata_property": "metadata_value"
  },
  "policy_name": "service_name",
  "policy_group": "test_group"
}
```

## Services

Services available from a Chef repository are parsed from the [policy files](https://docs.chef.io/policyfile/) stored in `policyfiles/*.rb`.
1 policy file is 1 service.

Services are being deployed by packaging the policy using [`chef install`](https://docs.chef.io/workstation/ctl_chef/#chef-install), [`chef export`](https://docs.chef.io/workstation/ctl_chef/#chef-export), which ensures packaging processes optimal and independent from 1 policy to another.

Then packaged services are uploaded on the node to configured and deployment is done remotely using [Chef Infra Client in local mode](https://docs.chef.io/ctl_chef_client/#run-in-local-mode) on the remote node.

## Test-wrapping cookbook `hpc_test`

If you have a cookbook named `hpc_test` in your Chef repository, then this plugin will wrap any run-list run in a local environment mode (used in tests) with the recipes `hpc_test::before_run` and `hpc_test::after_run`.

This way you can implement such recipes to adapt your Chef client runs to your test environment (like lack of connectivity, failing resources to be ignored...).

## Config DSL extension

### `helpers_including_recipes`

The `helpers_including_recipes` DSL helps understanding dependencies between cookbooks in your Chef repository.
This is used only by the Hybrid Platform Conductor processes that compute which services are being impacted by some git diffs. For example the [`get_impacted_nodes` executable](/docs/executables/get_impacted_nodes.md), and is completely optional.

This helper defines which recipes are being used by a given library helper.
For example if you define a helper named `my_configs` in a library that will use internally a recipe named `my_cookbook::configs` you will need to declare this dependency using the `helpers_including_recipes` for Hybrid Platforms Conductor to know about this dependency.
This way, if another recipe (let's say `my_cookbook::production`) uses this helper and a git diff reports a modification in the `my_cookbook::configs` recipe, every node using `my_cookbook::production` will be marked as impacted by such a git diff.

The helper takes a Hash as parameters: for each helper name, it gives a list of used recipes.

For example:
```ruby
helpers_including_recipes(
  my_configs: %w[my_cookbook::configs]
)
```

## Used credentials

| Credential | Usage
| --- | --- |

## Used Metadata

| Metadata | Type | Usage
| --- | --- | --- |
| `use_local_chef` | `Boolean` | If set to true, then run chef-client locally instead of deploying on a remote node |

## Used environment variables

| Variable | Usage
| --- | --- |

## External tools dependencies

* `chef` and `chef-client`: Chef Workstation executables, used to package policies and to run Chef Infra Client locally. They are resolved from the `PATH`, or taken from the default Chef Workstation installation directory (`/opt/chef-workstation/bin`).
* `curl`: Used to install Chef Workstation.
