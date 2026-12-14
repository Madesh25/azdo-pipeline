// One container app per environment. The pipeline deploys this.
@allowed(['staging', 'prod'])
param env string

@description('Full image reference, pinned by digest')
param image string
param version string
param location string = resourceGroup().location

resource containerEnv 'Microsoft.App/managedEnvironments@2024-03-01' existing = {
  name: 'cae-portfolio'
}

resource pullIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' existing = {
  name: 'id-portfolio-pull'
}

resource app 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'demo-${env}'
  location: location
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: { '${pullIdentity.id}': {} }
  }
  properties: {
    managedEnvironmentId: containerEnv.id
    configuration: {
      activeRevisionsMode: 'Single'
      ingress: { external: true, targetPort: 8000, allowInsecure: false }
      registries: [
        { server: split(image, '/')[0], identity: pullIdentity.id }
      ]
    }
    template: {
      containers: [
        {
          name: 'demo-app'
          image: image
          resources: { cpu: json('0.25'), memory: '0.5Gi' }
          env: [
            { name: 'APP_ENV', value: env }
            { name: 'APP_VERSION', value: version }
          ]
          probes: [
            { type: 'Readiness', httpGet: { path: '/healthz', port: 8000 } }
            { type: 'Liveness', httpGet: { path: '/healthz', port: 8000 } }
          ]
        }
      ]
      scale: { minReplicas: 0, maxReplicas: 1 }
    }
  }
}

output fqdn string = app.properties.configuration.ingress.fqdn
