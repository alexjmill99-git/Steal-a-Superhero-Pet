--!strict

-- ServerReady replicates on ReplicatedStorage.Shared, including to late joiners.
-- ClientReady is local to each player's running Client script.
return table.freeze({
	ServerReady = "ServerReady",
	ClientReady = "ClientReady",
})
