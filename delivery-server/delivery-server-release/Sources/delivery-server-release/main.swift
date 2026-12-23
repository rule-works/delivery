import Clever_Cloud
import Clever_Cloud_Release
import Delivery_Server_Release
import Docker
import Docker_Release
import Release_Command

await Release.Server.Command.main(try .delivery) { workspace in
    let docker = Docker.API.process(workspace.program)
    return .init(
        host: .clever(
            .process(workspace.program),
            application: .deliveryProduction,
            folder: workspace.deploy,
            program: workspace.program,
            write: workspace.write,
            read: workspace.read
        ),
        registry: .docker(docker, server: workspace.server, package: workspace.package),
        engine: .docker(docker)
    )
}
