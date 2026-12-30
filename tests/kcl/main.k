name = option("name") or "demo"

config = {
    kind = "ConfigMap"
    metadata.name = name
}
