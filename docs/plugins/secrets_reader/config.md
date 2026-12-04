# Secrets reader plugin: `config`

The `config` secrets reader plugin gets secrets from Procs defined in the [HPC configuration](/docs/config_dsl.md).
Each Proc is called for a given node and service to be deployed, and returns a Hash of secrets.

Secrets returned by all the Procs matching a node are safe-merged.
Conflicting values are reported as an error mentioning the path of the conflicting secret.

## Config DSL extension

### `secrets_from_config`

Set a secrets provider from a Proc.
The Proc takes the node and the service to be deployed as parameters, and returns a Hash of secrets.

Can be applied to subset of nodes using the [`for_nodes` DSL method](/docs/config_dsl.md#for_nodes).

Example:
```ruby
secrets_from_config do |node, service|
  {
    'my_secret' => "Value of my secret for #{node} and #{service}"
  }
end
```

## Used credentials

| Credential | Usage
| --- | ---

## Used Metadata

| Metadata | Type | Usage
| --- | --- | ---

## Used environment variables

| Variable | Usage
| --- | ---

## External tools dependencies

None
