import Foundation
import Network

public protocol TCPInputServerDelegate: AnyObject
{
    func clientCountChanged(count: Int)
}

public final class TCPInputServer
{
    private var listener: NWListener?
    private let port: NWEndpoint.Port
    private let queue = DispatchQueue(label: "com.dexdock.tcpserver", qos: .userInteractive)
    private var activeConnections: [NWConnection] = []
    private let inputInjector: InputInjector

    public weak var delegate: TCPInputServerDelegate?

    public init(port: UInt16 = 5901, inputInjector: InputInjector = .shared)
    {
        self.port = NWEndpoint.Port(rawValue: port) ?? .init(integerLiteral: 5901)
        self.inputInjector = inputInjector
    }

    public func start() throws
    {
        stop()

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true // Disable Nagle's algorithm for minimum KVM input latency

        let parameters = NWParameters(tls: nil, tcp: tcpOptions)
        parameters.allowLocalEndpointReuse = true

        let newListener = try NWListener(using: parameters, on: port)
        newListener.stateUpdateHandler =
        { [weak self] state in
            switch state
            {
                case .ready:
                    print("[TCPInputServer] Listening on port \(newListener.port?.rawValue ?? 0)")
                case .failed(let error):
                    print("[TCPInputServer] Listener failed: \(error)")
                    self?.stop()
                default:
                    break
            }
        }

        newListener.newConnectionHandler =
        { [weak self] connection in
            self?.handleNewConnection(connection)
        }

        newListener.start(queue: queue)
        self.listener = newListener
    }

    public func stop()
    {
        queue.async
        { [weak self] in
            guard let self = self else
            {
                return
            }
            for conn in self.activeConnections
            {
                conn.cancel()
            }
            self.activeConnections.removeAll()
            self.listener?.cancel()
            self.listener = nil
            self.notifyClientCount()
        }
    }

    private func handleNewConnection(_ connection: NWConnection)
    {
        queue.async
        { [weak self, weak connection] in
            guard let self = self, let connection = connection else
            {
                return
            }
            self.activeConnections.append(connection)
            self.notifyClientCount()

            connection.stateUpdateHandler =
            { [weak self, weak connection] state in
                switch state
                {
                    case .failed, .cancelled:
                        if let conn = connection
                        {
                            self?.removeConnection(conn)
                        }
                    default:
                        break
                }
            }

            connection.start(queue: self.queue)
            self.receiveNextCommand(on: connection)
        }
    }

    private func removeConnection(_ connection: NWConnection)
    {
        queue.async
        { [weak self] in
            guard let self = self else
            {
                return
            }
            self.activeConnections.removeAll
            {
                $0 === connection
            }
            self.notifyClientCount()
        }
    }

    private func notifyClientCount()
    {
        let count = activeConnections.count
        DispatchQueue.main.async
        { [weak self] in
            self?.delegate?.clientCountChanged(count: count)
        }
    }

    private func receiveNextCommand(on connection: NWConnection)
    {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096)
        { [weak self, weak connection] content, _, isComplete, error in
            guard let self = self, let connection = connection else
            {
                return
            }

            if let data = content, let text = String(data: data, encoding: .utf8)
            {
                // ponytail: newline-delimited command string, standard KVM streaming schema
                let lines = text.components(separatedBy: .newlines)
                for line in lines
                {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty
                    {
                        self.parseAndExecute(command: trimmed, connection: connection)
                    }
                }
            }

            if isComplete || error != nil
            {
                self.removeConnection(connection)
            }
            else
            {
                self.receiveNextCommand(on: connection)
            }
        }
    }

    // Command parser & executor
    private func parseAndExecute(command: String, connection: NWConnection)
    {
        let parts = command.split(separator: " ").map(String.init)
        guard let opcode = parts.first?.uppercased() else
        {
            return
        }

        switch opcode
        {
            case "MOVE":
                // Schema: MOVE <x> <y>
                if parts.count >= 3,
                   let x = Double(parts[1]),
                   let y = Double(parts[2])
                {
                    inputInjector.injectMouseMove(x: x, y: y)
                }

            case "CLICK":
                // Schema: CLICK <LEFT|RIGHT|MIDDLE> <DOWN|UP> [x y]
                if parts.count >= 3
                {
                    let button = parts[1]
                    let action = parts[2]
                    let x = parts.count >= 5 ? Double(parts[3]) : nil
                    let y = parts.count >= 5 ? Double(parts[4]) : nil
                    inputInjector.injectMouseButton(button: button, action: action, x: x, y: y)
                }

            case "SCROLL":
                // Schema: SCROLL <dX> <dY>
                if parts.count >= 3,
                   let dx = Int32(parts[1]),
                   let dy = Int32(parts[2])
                {
                    inputInjector.injectScroll(deltaX: dx, deltaY: dy)
                }

            case "KEY":
                // Schema: KEY <DOWN|UP> <keyCode> [modifier1,modifier2...]
                if parts.count >= 3,
                   let keyCode = UInt16(parts[2])
                {
                    let isDown = parts[1].uppercased() == "DOWN"
                    var modifiers: [String] = []
                    if parts.count >= 4
                    {
                        modifiers = parts[3].components(separatedBy: ",")
                    }
                    inputInjector.injectKey(keyCode: keyCode, isDown: isDown, modifiers: modifiers)
                }

            case "PING":
                let pongData = "PONG\n".data(using: .utf8)!
                connection.send(content: pongData, completion: .idempotent)

            default:
                break
        }
    }
}
