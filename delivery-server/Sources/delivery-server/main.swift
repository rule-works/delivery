import Command
import Delivery
import Delivery_Server

await Command.main(Delivery.Server.Command.self, initial: .init(), arguments: Command.arguments(appending: "DELIVERY_FLAGS"))
